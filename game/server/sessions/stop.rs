//! Operator stop for an explicitly launched headless host only.
use super::SessionState;
use crate::server::{authority::poll_restoration_stop, live::worker::Worker, simulation::Tick};
use bevy::prelude::*;
use lightyear::prelude::server::{Started, Stop, Stopped};
use std::{
    path::PathBuf,
    sync::{Arc, OnceLock},
    time::{Duration, Instant},
};

const STOP_LIMIT: Duration = Duration::from_secs(5);

#[derive(Resource, Default)]
struct OperatorStop {
    request: Arc<OnceLock<Result<Instant, ()>>>,
    draining: bool,
    closing: Option<Entity>,
    sampled_request: Option<Result<Instant, ()>>,
    restoration_terminal: Option<bool>,
    faulted: bool,
}

/// Whether shutdown may start now, and whether a session fault already closed it.
/// A faulted session never steps again, so it has no backlog left to drain.
fn ready(state: SessionState, outstanding: u64) -> Option<bool> {
    match state {
        SessionState::Closed => Some(true),
        SessionState::Open if outstanding == 0 => Some(false),
        _ => None,
    }
}

pub(in crate::server) fn install(app: &mut App) -> Result<(), String> {
    let Some(path) = std::env::var_os("WRECKSHOP_HOST_QUIT_FILE").map(PathBuf::from) else {
        return Ok(());
    };
    if !path.is_absolute() || path.try_exists().unwrap_or(true) {
        return Err("host quit marker must be an absent absolute path".into());
    }
    // No file operations on the tick thread. Dropping the app releases the
    // only strong reference, including on an early boot failure.
    let stop = OperatorStop::default();
    let request = Arc::downgrade(&stop.request);
    std::thread::Builder::new()
        .name("host-stop".into())
        .spawn(move || {
            while request.strong_count() != 0 {
                match path.try_exists() {
                    Ok(false) => std::thread::sleep(Duration::from_millis(25)),
                    observed => {
                        if let Some(signal) = request.upgrade() {
                            let _ = signal.set(observed.map(|_| Instant::now()).map_err(|_| ()));
                        }
                        break;
                    }
                }
            }
        })
        .map_err(|_| "could not start host stop observer")?;
    app.insert_resource(stop)
        .add_systems(Last, (poll_restoration, poll).chain());
    Ok(())
}

fn poll_restoration(world: &mut World) {
    let request = world.resource::<OperatorStop>().request.get().copied();
    // Both Last systems use this same marker observation. A marker arriving
    // between them is processed on the next pass before shutdown can start.
    let terminal = if matches!(request, Some(Ok(at)) if at.elapsed() < STOP_LIMIT) {
        poll_restoration_stop(world)
    } else {
        None
    };
    let mut stop = world.resource_mut::<OperatorStop>();
    stop.sampled_request = request;
    stop.restoration_terminal = terminal;
}

fn complete(
    worker: Option<bool>,
    restoration: Option<bool>,
    transport: bool,
    state: SessionState,
) -> Result<bool, &'static str> {
    match (worker, restoration) {
        (Some(false), _) => Err("host worker shutdown failed"),
        (_, Some(false)) => Err("host worker restoration cleanup failed"),
        (Some(true), Some(true)) => Ok(transport && state == SessionState::Closed),
        _ => Ok(false),
    }
}

fn poll(
    mut stop: ResMut<OperatorStop>,
    state: Res<State<SessionState>>,
    mut next: ResMut<NextState<SessionState>>,
    tick: Res<Tick>,
    worker: Res<Worker>,
    started: Query<Entity, With<Started>>,
    stopped: Query<(), With<Stopped>>,
    mut commands: Commands,
    mut exit: MessageWriter<AppExit>,
) {
    let Some(request) = stop.sampled_request else {
        return;
    };
    let Ok(at) = request else {
        eprintln!("host stop observation failed");
        exit.write(AppExit::error());
        return;
    };
    if !stop.draining {
        println!("host_stop phase=requested");
        stop.draining = true;
    }
    if at.elapsed() >= STOP_LIMIT {
        eprintln!("host stop deadline exceeded");
        exit.write(AppExit::error());
        return;
    }

    if let Some(endpoint) = stop.closing {
        let terminal = complete(
            worker.shutdown_complete(),
            stop.restoration_terminal,
            stopped.contains(endpoint),
            *state.get(),
        );
        if at.elapsed() >= STOP_LIMIT {
            eprintln!("host stop deadline exceeded during terminal observation");
            exit.write(AppExit::error());
            return;
        }
        match terminal {
            Err(error) => {
                eprintln!("{error}");
                exit.write(AppExit::error());
            }
            Ok(true) if stop.faulted => {
                eprintln!("host stopped after a session fault");
                exit.write(AppExit::error());
            }
            Ok(true) => {
                println!("host_stop phase=complete");
                exit.write(AppExit::Success);
            }
            _ => {}
        }
        return;
    }
    // Last runs after the fixed loop. Do not abandon a partially drained
    // backlog. The next state transition precedes the next fixed loop.
    let Some(faulted) = ready(*state.get(), tick.outstanding()) else {
        return;
    };
    let Ok(endpoint) = started.single() else {
        eprintln!("host stop requires one running endpoint");
        exit.write(AppExit::error());
        return;
    };
    stop.closing = Some(endpoint);
    stop.faulted = faulted;
    if !faulted {
        next.set(SessionState::Closed);
    }
    commands.trigger(Stop { entity: endpoint });
    worker.request_shutdown();
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{
        runtime::addon_host::Selection,
        server::{
            app,
            sessions::Session,
            simulation::{SoloClock, Trace},
        },
    };
    use bevy::time::TimeUpdateStrategy;
    use lightyear::{
        core::{tick::TickDuration, timeline::LocalTimeline},
        prelude::server::{Server, ServerPlugins},
    };

    #[derive(Resource, Default)]
    struct FixedVisits(u64);

    fn observe_fixed(mut visits: ResMut<FixedVisits>) {
        visits.0 += 1;
    }

    fn update_clock(host: &mut App, milliseconds: u64) {
        host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::from_millis(
            milliseconds,
        )));
        host.update();
    }

    fn open_clock() -> App {
        let mut host = headless();
        host.init_resource::<FixedVisits>()
            .add_systems(FixedLast, observe_fixed);
        host.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        update_clock(&mut host, 0);
        host
    }

    fn assert_clock(host: &App, completed: u64, debt: u64) {
        let world = host.world();
        let tick = world.resource::<Tick>();
        assert_eq!((tick.committed(), tick.outstanding()), (completed, debt));
        assert_eq!(world.resource::<FixedVisits>().0, completed);
        assert_eq!(
            u64::from(world.resource::<LocalTimeline>().tick().0),
            completed
        );
    }

    fn assert_phase(host: &App, nanos: u64) {
        let world = host.world();
        assert_eq!(
            world.resource::<Time<Fixed>>().overstep(),
            Duration::from_nanos(nanos)
        );
        let frame = world.resource::<Time<Virtual>>();
        let generic = world.resource::<Time>();
        assert_eq!(generic.delta(), frame.delta());
        assert_eq!(generic.elapsed(), frame.elapsed());
    }

    fn headless() -> App {
        let mut host = app(Selection {
            experience: "blank".into(),
            mode: None,
            client: Vec::new(),
            server: Vec::new(),
        });
        host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
        host.finish();
        host.cleanup();
        host.update();
        host
    }

    include!("cases/stop/cold_host_stays_idle_without_live_installation.rs");

    include!("cases/stop/headless_host_catches_up_without_losing_ticks_and_closes_once.rs");

    include!("cases/stop/authoritative_clock_admits_irregular_minute.rs");

    include!("cases/stop/authoritative_clock_drains_stall_with_new_arrivals.rs");

    include!("cases/stop/stock_clock_misses_sixtieth_tick_after_stall.rs");

    include!("cases/stop/solo_pause_preserves_fraction_and_shared_clock_refuses_pause.rs");

    include!("cases/stop/operator_stop_requires_closed_session_transport_and_clean_worker.rs");

    include!("cases/stop/operator_stop_proceeds_after_a_session_fault.rs");
}
