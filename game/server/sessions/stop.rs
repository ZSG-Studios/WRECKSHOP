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
    if *state.get() != SessionState::Open || tick.outstanding() != 0 {
        return;
    }
    let Ok(endpoint) = started.single() else {
        eprintln!("host stop requires one running endpoint");
        exit.write(AppExit::error());
        return;
    };
    stop.closing = Some(endpoint);
    next.set(SessionState::Closed);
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

    #[test]
    fn cold_host_stays_idle_without_live_installation() {
        let mut host = headless();
        let period = Duration::from_nanos(16_666_667);
        let world = host.world_mut();
        assert_eq!(world.resource::<Time<Fixed>>().timestep(), period);
        assert_eq!(world.resource::<TickDuration>().0, period);
        assert_eq!(
            *world.resource::<State<SessionState>>().get(),
            SessionState::Idle
        );
        assert_eq!(world.resource::<Tick>().committed(), 0);
        assert!(!world.contains_resource::<Worker>());
        assert_eq!(world.query::<&Session>().iter(world).count(), 0);
    }

    #[test]
    fn headless_host_catches_up_without_losing_ticks_and_closes_once() {
        let mut host = headless();
        host.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        host.update();
        let world = host.world_mut();
        assert_eq!(world.query::<&Session>().iter(world).count(), 1);
        host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::from_secs(1)));
        host.update();
        let tick = host.world().resource::<Tick>();
        assert_eq!((tick.committed(), tick.outstanding()), (8, 52));
        host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
        for _ in 0..7 {
            host.update();
        }
        let tick = host.world().resource::<Tick>();
        assert_eq!((tick.committed(), tick.outstanding()), (60, 0));
        host.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Closed);
        host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::from_secs(1)));
        host.update();
        let world = host.world_mut();
        assert_eq!(world.query::<&Session>().iter(world).count(), 0);
        assert_eq!(world.resource::<Tick>().committed(), 60);
    }

    #[test]
    fn authoritative_clock_admits_irregular_minute() {
        let mut host = open_clock();
        // Each independent group is exactly 100 ms and owes six ticks.
        for group in 1..=600 {
            for (milliseconds, nanos) in
                [(7, 7_000_000), (11, 1_333_333), (29, 13_666_666), (53, 0)]
            {
                update_clock(&mut host, milliseconds);
                assert_phase(&host, nanos);
                assert_eq!(
                    host.world().resource::<Time<Virtual>>().delta(),
                    Duration::from_millis(milliseconds)
                );
            }
            assert_clock(&host, group * 6, 0);
        }
        let trace = host.world().resource::<Trace>();
        assert_eq!(trace.dropped(), 0);
        assert!(trace.records().iter().map(|row| row.tick).eq(1..=3600));
    }

    #[test]
    fn authoritative_clock_drains_stall_with_new_arrivals() {
        let mut host = open_clock();
        update_clock(&mut host, 1000);
        assert_clock(&host, 8, 52);
        assert_phase(&host, 0);
        // These inputs add 100 ms, or six more due ticks, while servicing debt.
        for (milliseconds, completed, debt, nanos) in [
            (4, 16, 44, 4_000_000),
            (11, 24, 36, 15_000_000),
            (25, 32, 30, 6_666_666),
            (7, 40, 22, 13_666_666),
            (13, 48, 15, 10_000_000),
            (20, 56, 8, 13_333_333),
            (20, 64, 2, 0),
            (0, 66, 0, 0),
        ] {
            update_clock(&mut host, milliseconds);
            assert_clock(&host, completed, debt);
            assert_phase(&host, nanos);
        }
        let trace = host.world().resource::<Trace>();
        assert_eq!(trace.dropped(), 0);
        assert!(trace.records().iter().map(|row| row.tick).eq(1..=66));
    }

    #[test]
    fn stock_clock_misses_sixtieth_tick_after_stall() {
        let mut host = App::new();
        host.add_plugins((
            MinimalPlugins,
            bevy::state::app::StatesPlugin,
            ServerPlugins::default(),
        ))
        .init_resource::<FixedVisits>()
        .add_systems(FixedLast, observe_fixed);
        host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
        host.finish();
        host.cleanup();
        host.update();
        update_clock(&mut host, 1000);
        let world = host.world();
        // Stock Bevy clamps virtual time to 250 ms. The stock Lightyear
        // duration fits 14 whole steps into that interval.
        assert_eq!(world.resource::<FixedVisits>().0, 14);
        assert_eq!(world.resource::<LocalTimeline>().tick().0, 14);
    }

    #[test]
    fn solo_pause_preserves_fraction_and_shared_clock_refuses_pause() {
        let mut solo = open_clock();
        solo.init_resource::<SoloClock>();
        update_clock(&mut solo, 10);
        assert_phase(&solo, 10_000_000);
        solo.world_mut()
            .resource_mut::<SoloClock>()
            .set_paused(true);
        update_clock(&mut solo, 0);
        update_clock(&mut solo, 600);
        assert_clock(&solo, 0, 0);
        assert_phase(&solo, 10_000_000);
        solo.world_mut()
            .resource_mut::<SoloClock>()
            .set_paused(false);
        update_clock(&mut solo, 400);
        assert_clock(&solo, 0, 0);
        assert_phase(&solo, 10_000_000);
        update_clock(&mut solo, 6);
        assert_clock(&solo, 0, 0);
        assert_phase(&solo, 16_000_000);
        update_clock(&mut solo, 1);
        assert_clock(&solo, 1, 0);
        assert_phase(&solo, 333_333);

        // Enter pause just across a boundary. Keep the whole tick owed.
        update_clock(&mut solo, 16);
        assert_clock(&solo, 1, 0);
        assert_phase(&solo, 16_333_333);
        solo.world_mut()
            .resource_mut::<SoloClock>()
            .set_paused(true);
        update_clock(&mut solo, 1);
        assert_clock(&solo, 1, 1);
        assert_phase(&solo, 666_666);
        solo.world_mut()
            .resource_mut::<SoloClock>()
            .set_paused(false);
        update_clock(&mut solo, 0);
        assert_clock(&solo, 2, 0);
        assert_phase(&solo, 666_666);

        let mut shared = open_clock();
        shared.world_mut().spawn(Server);
        shared.init_resource::<SoloClock>();
        shared
            .world_mut()
            .resource_mut::<SoloClock>()
            .set_paused(true);
        update_clock(&mut shared, 0);
        update_clock(&mut shared, 1000);
        assert_clock(&shared, 8, 52);
        assert_phase(&shared, 0);
    }

    #[test]
    fn operator_stop_requires_closed_session_transport_and_clean_worker() {
        use SessionState::{Closed, Open};
        assert_eq!(complete(Some(true), Some(true), true, Closed), Ok(true));
        assert_eq!(complete(Some(true), Some(true), true, Open), Ok(false));
        assert_eq!(complete(Some(true), Some(true), false, Closed), Ok(false));
        assert_eq!(complete(None, Some(true), true, Closed), Ok(false));
        assert!(complete(Some(false), Some(true), true, Closed).is_err());
        assert_eq!(complete(Some(true), None, true, Closed), Ok(false));
        assert!(complete(Some(true), Some(false), true, Closed).is_err());
    }
}
