//! Runs the 0A scenario once and prints what happened, for `xmake ws world`.
//!
//! The worker count is fixed per process, so each configuration is its own run.
//! After `ready` it waits for standard input to close, so the launcher can look
//! at the live process.
use std::{
    env,
    error::Error,
    io,
    num::NonZero,
    sync::{
        Arc, Mutex,
        atomic::{AtomicUsize, Ordering},
    },
};

use bevy_tasks::{TaskPool, TaskPoolBuilder, futures_lite::future::yield_now};
use bevy_transform::components::Transform;
use wreckshop_world::*;

const USAGE: &str =
    "usage: world-probe <workers> <ascending | descending> [--commit-as-completed | --hang]";
const OWNER: Owner = Owner(NonZero::<u32>::MIN);
const JOBS: usize = 8;

/// Deliberate faults for the controls that must fail.
#[derive(Clone, Copy, PartialEq)]
enum Fault {
    CommitAsCompleted,
    Hang,
}

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let (workers, order, fault) = match args[..] {
        [workers, order] => (workers, order, None),
        [workers, order, "--commit-as-completed"] => {
            (workers, order, Some(Fault::CommitAsCompleted))
        }
        [workers, order, "--hang"] => (workers, order, Some(Fault::Hang)),
        _ => return Err(USAGE.into()),
    };
    let workers: NonZero<usize> = workers.parse().map_err(|_| USAGE)?;
    let descending = match order {
        "ascending" => false,
        "descending" => true,
        _ => return Err(USAGE.into()),
    };

    let compute = start_compute_workers(workers);
    let started = Arc::new(AtomicUsize::new(0));
    let stopped = Arc::new(AtomicUsize::new(0));
    let (start, stop) = (Arc::clone(&started), Arc::clone(&stopped));
    let pool = TaskPoolBuilder::new()
        .num_threads(workers.get())
        .on_thread_spawn(move || {
            start.fetch_add(1, Ordering::Relaxed);
        })
        .on_thread_destroy(move || {
            stop.fetch_add(1, Ordering::Relaxed);
        })
        .build();

    hierarchy()?;
    let completed = ordering(&pool, descending, fault)?;
    println!("completed {}", join(&completed));
    println!("workers compute {compute} jobs {}", pool.thread_num());
    println!("ready");
    io::copy(&mut io::stdin().lock(), &mut io::sink())?;

    drop(pool);
    println!(
        "stopped {} of {}",
        stopped.load(Ordering::Relaxed),
        started.load(Ordering::Relaxed)
    );
    Ok(())
}

fn id(value: u64) -> Result<ObjectId, Box<dyn Error>> {
    Ok(ObjectId(NonZero::new(value).ok_or("IDs start at 1")?))
}

fn world(value: u64) -> Result<ObjectWorld, Box<dyn Error>> {
    let id = WorldId(NonZero::new(value).ok_or("IDs start at 1")?);
    Ok(ObjectWorld::new(id, Realm::Server)?)
}

fn prop(
    value: u64,
    parent: Option<Handle>,
    [x, y, z]: [f32; 3],
) -> Result<ObjectSpec, Box<dyn Error>> {
    Ok(ObjectSpec {
        id: id(value)?,
        kind: Kind::Prop,
        owner: OWNER,
        parent,
        local: Transform::from_xyz(x, y, z),
    })
}

fn hierarchy() -> Result<(), Box<dyn Error>> {
    let mut world = world(1)?;
    let a = world.create(prop(1, None, [2.0, 0.0, 0.0])?)?;
    let b = world.create(prop(2, Some(a), [0.0, 3.0, 0.0])?)?;
    world.update();
    print_pose(&world, b)?;
    if let Err(WorldError::Cycle { child, parent }) = world.reparent(a, b) {
        println!("refused cycle {child} under {parent}");
    }
    world.update();
    print_pose(&world, b)?;

    world.detach(b)?;
    world.destroy(a)?;
    let c = world.create(prop(3, None, [-4.0, 1.0, 0.0])?)?;
    if c.slot() == a.slot() && c.generation() != a.generation() {
        println!("slot reused");
    }
    print_refusal(&mut world, a);
    world.update();
    print_lines(&world.report());

    let snapshot = world.snapshot();
    drop(world);
    let mut restored = ObjectWorld::restore(&snapshot, Realm::Server)?;
    println!("restored");
    for old in [a, b, c] {
        print_refusal(&mut restored, old);
    }
    if let Err(WorldError::UnknownId(id)) = restored.resolve(id(1)?) {
        println!("unknown {id}");
    }
    restored.update();
    print_lines(&restored.report());
    Ok(())
}

/// Each job proposes a move. Jobs finish in the requested order, and the moves
/// are committed in request order. Returns the IDs in the order jobs finished.
fn ordering(
    pool: &TaskPool,
    descending: bool,
    fault: Option<Fault>,
) -> Result<Vec<u64>, Box<dyn Error>> {
    let mut world = world(2)?;
    let mut handles = Vec::with_capacity(JOBS);
    for job in 1..=JOBS as u64 {
        handles.push(world.create(prop(100 + job, None, [0.0; 3])?)?);
    }

    let completed = Mutex::new(Vec::with_capacity(JOBS));
    let finished = &completed;
    // Printed last before the jobs, so a hang after this line is a hang in them.
    println!("ordering");
    let proposals = run_jobs(
        pool,
        (0..JOBS).map(|job| async move {
            if fault == Some(Fault::Hang) {
                std::future::pending::<()>().await;
            }
            let step = (job + 1) as f32;
            let position = [step, step * step, 0.0];
            let turn = if descending { JOBS - 1 - job } else { job };
            loop {
                {
                    let mut finished = finished.lock().expect("no job panics while finishing");
                    if finished.len() == turn {
                        finished.push(job);
                        return position;
                    }
                }
                yield_now().await;
            }
        }),
    );
    let completed = completed.into_inner()?;

    let request_order: Vec<usize> = (0..JOBS).collect();
    let commit_order = match fault {
        Some(Fault::CommitAsCompleted) => &completed,
        _ => &request_order,
    };
    for &job in commit_order {
        world.move_to(handles[job], proposals[job])?;
    }
    world.update();
    print_lines(&world.report());
    Ok(completed.iter().map(|&job| 101 + job as u64).collect())
}

fn print_pose(world: &ObjectWorld, object: Handle) -> Result<(), Box<dyn Error>> {
    let [x, y, z] = world.pose(object)?.translation().to_array();
    println!("pose 2 at {x} {y} {z}");
    Ok(())
}

fn print_refusal(world: &mut ObjectWorld, old: Handle) {
    match world.move_to(old, [9.0; 3]) {
        Err(WorldError::Stale(HandleField::Epoch)) => println!("refused old epoch"),
        Err(WorldError::Stale(HandleField::Generation)) => println!("refused old generation"),
        other => println!("unexpected {other:?}"),
    }
}

fn print_lines(lines: &[String]) {
    for line in lines {
        println!("{line}");
    }
}

fn join(ids: &[u64]) -> String {
    ids.iter().map(u64::to_string).collect::<Vec<_>>().join(" ")
}
