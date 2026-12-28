//! Starts one experience without a window, enters its session, leaves it and exits.
use super::addon_host::{Catalog, Selection};
use crate::server::sessions::{self, Session, SessionState};
use bevy::{
    ecs::{entity_disabling::Disabled, query::Allow},
    prelude::*,
    state::app::StatesPlugin,
    tasks::{AsyncComputeTaskPool, ComputeTaskPool, IoTaskPool, TaskPool},
};
use std::{
    path::Path,
    thread,
    time::{Duration, Instant},
};

/// How long tasks may take to end after the session before they count as left over.
const TASK_LIMIT: Duration = Duration::from_secs(5);

/// What happened, in order. Each line is printed at once, so a refused start
/// prints none and a repeated entry or exit shows up.
#[derive(Resource, Default)]
struct Report(Vec<String>);

impl Report {
    fn line(&mut self, line: impl Into<String>) {
        let line = line.into();
        println!("{line}");
        self.0.push(line);
    }
}

pub fn run(packages: &Path, experience: &str) -> Result<(), String> {
    let selection = Catalog::open(packages)?.select(experience)?;
    require_no_guests(&selection)?;
    crate::app_result(
        session_app(selection).run(),
        &format!("experience {experience}: the session"),
    )?;
    println!("{}", check_tasks(TASK_LIMIT)?);
    Ok(())
}

/// What `check_tasks` found when nothing is left.
const NO_TASKS: &str = "tasks unfinished 0\ntasks tied to one thread 0";

/// Checks the tasks in Bevy's executors: its three pools and those tied to one thread.
/// Returns the lines to report, so the program cannot report the result without the check.
///
/// Threads that Bevy does not own, such as those of `blocking`, are not seen.
fn check_tasks(limit: Duration) -> Result<&'static str, String> {
    require_idle(
        &[
            ("compute", ComputeTaskPool::get()),
            ("async compute", AsyncComputeTaskPool::get()),
            ("IO", IoTaskPool::get()),
        ],
        limit,
    )?;
    Ok(NO_TASKS)
}

/// Names the tasks that only one thread can run, such as those from `spawn_local`.
const ONE_THREAD: &str = "one thread";

/// Waits until neither a pool nor any thread has an unfinished task, or names those
/// that still do. One that ends within the limit passes silently.
///
/// Two clean passes in a row catch one task that hands work to a pool already
/// checked. They do not prove that there was no longer chain of such handoffs.
fn require_idle(pools: &[(&str, &TaskPool)], limit: Duration) -> Result<(), String> {
    let deadline = Instant::now() + limit;
    let mut clean = 0;
    loop {
        let expired = Instant::now() >= deadline;
        run_local_tasks(pools);
        let mut busy: Vec<_> = pools
            .iter()
            .filter(|(_, pool)| !pool.is_idle())
            .map(|(name, _)| *name)
            .collect();
        if TaskPool::thread_tasks() > 0 {
            busy.push(ONE_THREAD);
        }
        if busy.is_empty() {
            clean += 1;
            if clean == 2 {
                return Ok(());
            }
            continue;
        }
        if expired {
            return Err(format!(
                "tasks unfinished after {limit:?} in: {}",
                busy.join(", ")
            ));
        }
        clean = 0;
        thread::sleep(Duration::from_millis(1));
    }
}

/// Tasks of the current thread advance only when it runs them. The app did that
/// on every update and has stopped. The bound matches Bevy's own.
fn run_local_tasks(pools: &[(&str, &TaskPool)]) {
    for (_, pool) in pools {
        pool.with_local_executor(|executor| {
            for _ in 0..100 {
                executor.try_tick();
            }
        });
    }
}

/// No guest host exists before LIVE-01. Starting such an experience without its
/// guests would report a session that never ran it.
fn require_no_guests(selection: &Selection) -> Result<(), String> {
    let addon = selection.client.iter().chain(&selection.server).next();
    let need = match (addon, &selection.mode) {
        (Some(addon), _) => format!("addon {addon}"),
        (None, Some(mode)) => format!("game mode {mode}"),
        (None, None) => return Ok(()),
    };
    Err(format!(
        "experience {} needs {need}, and this build cannot run guests",
        selection.experience
    ))
}

fn session_app(selection: Selection) -> App {
    let mut app = App::new();
    app.add_plugins((
        MinimalPlugins,
        TransformPlugin,
        StatesPlugin,
        crate::simulation,
        sessions::lifecycle,
    ))
    .insert_resource(selection)
    .init_resource::<Report>()
    .add_systems(Startup, open)
    .add_systems(OnEnter(SessionState::Open), entered)
    .add_systems(Update, close.run_if(in_state(SessionState::Open)))
    .add_systems(OnExit(SessionState::Open), left)
    .add_systems(OnEnter(SessionState::Closed), finish);
    app
}

fn open(
    selection: Res<Selection>,
    mut report: ResMut<Report>,
    mut state: ResMut<NextState<SessionState>>,
) {
    let names = |addons: &[String]| {
        if addons.is_empty() {
            "none".to_owned()
        } else {
            addons.join(", ")
        }
    };
    report.line(format!("loaded {}", selection.experience));
    report.line(format!(
        "mode {}",
        selection.mode.as_deref().unwrap_or("none")
    ));
    report.line(format!("client {}", names(&selection.client)));
    report.line(format!("server {}", names(&selection.server)));
    state.set(SessionState::Open);
}

fn entered(mut report: ResMut<Report>) {
    report.line("session entered");
}

fn close(mut state: ResMut<NextState<SessionState>>) {
    state.set(SessionState::Closed);
}

fn left(mut report: ResMut<Report>) {
    report.line("session left");
}

type SessionOwned = (
    Or<(With<Session>, With<DespawnOnExit<SessionState>>)>,
    Allow<Disabled>,
);

/// Bevy despawns the session's entities before it enters `Closed`, so any that
/// are still here have leaked. An entity spawned with neither component is not
/// counted. LIVE-01 needs a wider check once guests can spawn entities.
fn finish(
    owned: Query<(), SessionOwned>,
    mut report: ResMut<Report>,
    mut exit: MessageWriter<AppExit>,
) {
    let remaining = owned.iter().count();
    report.line(format!("remaining {remaining}"));
    exit.write(if remaining == 0 {
        AppExit::Success
    } else {
        AppExit::error()
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use bevy::tasks::{TaskPoolBuilder, block_on};
    use std::{
        future::pending,
        sync::{Mutex, MutexGuard, PoisonError, mpsc},
    };

    fn blank_app() -> App {
        session_app(Selection {
            experience: "blank".into(),
            mode: None,
            client: Vec::new(),
            server: Vec::new(),
        })
    }

    fn finish_session(mut app: App) -> (AppExit, Vec<String>) {
        app.finish();
        app.cleanup();
        for _ in 0..10 {
            app.update();
            if let Some(exit) = app.should_exit() {
                return (exit, app.world().resource::<Report>().0.clone());
            }
        }
        panic!("the session did not end");
    }

    #[test]
    fn session_is_entered_and_left_once() {
        let (exit, lines) = finish_session(blank_app());
        assert_eq!(exit, AppExit::Success);
        assert_eq!(
            lines,
            [
                "loaded blank",
                "mode none",
                "client none",
                "server none",
                "session entered",
                "session left",
                "remaining 0",
            ]
        );
    }

    #[test]
    fn one_session_exists_while_open_and_none_after() {
        let mut app = blank_app();
        app.finish();
        app.cleanup();
        let mut opened = false;
        for _ in 0..10 {
            app.update();
            let world = app.world_mut();
            let sessions = world
                .query_filtered::<(), With<Session>>()
                .iter(world)
                .count();
            let state = *world.resource::<State<SessionState>>().get();
            opened |= state == SessionState::Open;
            assert_eq!(
                sessions,
                usize::from(state == SessionState::Open),
                "{state:?}"
            );
            if app.should_exit().is_some() {
                assert!(opened);
                assert_eq!(state, SessionState::Closed);
                return;
            }
        }
        panic!("the session did not end");
    }

    #[test]
    fn a_leaked_session_entity_is_counted() {
        let mut app = blank_app();
        app.add_systems(OnEnter(SessionState::Open), |mut commands: Commands| {
            commands.spawn(Session);
        });
        let (exit, lines) = finish_session(app);
        assert_eq!(exit, AppExit::error());
        assert_eq!(lines.last().map(String::as_str), Some("remaining 1"));
    }

    const SHORT: Duration = Duration::from_millis(100);

    fn small_pool() -> TaskPool {
        TaskPoolBuilder::new().num_threads(2).build()
    }

    /// The places that still have a task after a short wait. Tests share the count of
    /// tasks tied to one thread, so `ONE_THREAD` may come from another test.
    fn busy(result: Result<impl std::fmt::Debug, String>) -> Vec<String> {
        let error = result.unwrap_err();
        let names = error.strip_prefix("tasks unfinished after 100ms in: ");
        names.unwrap().split(", ").map(str::to_owned).collect()
    }

    /// For tests that leave a task tied to one thread. Without it one could pass on the
    /// other's task.
    fn only_thread_task() -> MutexGuard<'static, ()> {
        static TURN: Mutex<()> = Mutex::new(());
        TURN.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Other tests use the same pools, so their work may be named as well.
    #[test]
    fn a_task_in_each_global_pool_is_found() {
        App::new().add_plugins(MinimalPlugins);
        let pools: [(&str, &TaskPool); 3] = [
            ("compute", ComputeTaskPool::get()),
            ("async compute", AsyncComputeTaskPool::get()),
            ("IO", IoTaskPool::get()),
        ];
        for (name, pool) in pools {
            let task = pool.spawn(pending::<()>());
            let named = busy(check_tasks(SHORT));
            assert!(named.iter().any(|pool| pool == name), "{name}: {named:?}");

            drop(task);
            assert_eq!(
                check_tasks(TASK_LIMIT),
                Ok("tasks unfinished 0\ntasks tied to one thread 0")
            );
        }
    }

    #[test]
    fn an_unfinished_worker_task_is_found() {
        let (left, clean) = (small_pool(), small_pool());
        let pools = [("left", &left), ("clean", &clean)];
        let task = left.spawn(pending::<()>());
        let named = busy(require_idle(&pools, SHORT));
        assert!(named.iter().any(|name| name == "left"), "{named:?}");
        assert!(!named.iter().any(|name| name == "clean"), "{named:?}");

        drop(task);
        assert_eq!(require_idle(&pools, TASK_LIMIT), Ok(()));
    }

    #[test]
    fn an_unfinished_main_thread_task_is_found() {
        let _turn = only_thread_task();
        let (first, second) = (small_pool(), small_pool());
        let pools = [("first", &first), ("second", &second)];
        let task = first.spawn_local(pending::<()>());
        assert_eq!(busy(require_idle(&pools, SHORT)), [ONE_THREAD]);

        drop(task);
        assert_eq!(require_idle(&pools, TASK_LIMIT), Ok(()));
    }

    /// The pool itself looks idle here. Only the worker that started the task can run it.
    #[test]
    fn an_unfinished_task_tied_to_a_worker_is_found() {
        let _turn = only_thread_task();
        App::new().add_plugins(MinimalPlugins);
        let (first, second) = (small_pool(), small_pool());
        block_on(first.spawn(async {
            IoTaskPool::get().spawn_local(pending::<()>()).detach();
        }));
        let pools = [("first", &first), ("second", &second)];
        assert_eq!(busy(require_idle(&pools, SHORT)), [ONE_THREAD]);

        // Ends the workers, and with them their own tasks.
        drop(first);
        assert_eq!(require_idle(&[("second", &second)], TASK_LIMIT), Ok(()));
    }

    /// Systems tied to the main thread take this path.
    #[test]
    fn an_unfinished_thread_executor_task_is_found() {
        let _turn = only_thread_task();
        let pool = small_pool();
        let executor = TaskPool::get_thread_executor();
        let task = executor.spawn(pending::<()>());
        assert_eq!(busy(require_idle(&[("test", &pool)], SHORT)), [ONE_THREAD]);

        drop(task);
        // Nothing else runs this executor, so finish the cancellation here.
        assert!(executor.ticker().unwrap().try_tick());
        assert_eq!(require_idle(&[("test", &pool)], TASK_LIMIT), Ok(()));
    }

    /// Dropping a task's values can still do work, so the task must count until then.
    #[test]
    fn a_task_cancelled_before_it_ran_counts_until_its_values_drop() {
        struct CountOnDrop(mpsc::Sender<usize>);
        impl Drop for CountOnDrop {
            fn drop(&mut self) {
                self.0.send(TaskPool::thread_tasks()).unwrap();
            }
        }

        let _turn = only_thread_task();
        let pool = small_pool();
        let pools = [("test", &pool)];
        let (sender, counts) = mpsc::channel();
        // A system of another test may hide one early drop, but not all of these.
        for _ in 0..100 {
            let value = CountOnDrop(sender.clone());
            // A task that did run would send an extra 0.
            drop(pool.spawn_local(async move { value.0.send(0).unwrap() }));
            run_local_tasks(&pools);
        }
        drop(sender);
        let counts: Vec<_> = counts.iter().collect();
        assert_eq!(counts.len(), 100);
        assert!(counts.iter().all(|count| *count > 0), "{counts:?}");
        assert_eq!(require_idle(&pools, TASK_LIMIT), Ok(()));
    }

    #[test]
    fn a_task_that_ends_within_the_limit_passes() {
        let pool = small_pool();
        let (release, wait) = mpsc::channel::<()>();
        pool.spawn(async move { wait.recv() }).detach();
        assert!(!pool.is_idle());

        let releaser = thread::spawn(move || {
            thread::sleep(SHORT);
            drop(release);
        });
        assert_eq!(require_idle(&[("test", &pool)], TASK_LIMIT), Ok(()));
        releaser.join().unwrap();
    }
}
