//! Starts one experience without a window, enters its session, leaves it and exits.
use super::addon_host::{Catalog, Selection};
use crate::server::sessions::{self, Session, SessionState};
use bevy::{
    ecs::{entity_disabling::Disabled, query::Allow},
    prelude::*,
    state::app::StatesPlugin,
};
use std::path::Path;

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
    )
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
}
