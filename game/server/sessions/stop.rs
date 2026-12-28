//! Operator stop for an explicitly launched headless host only.
use super::SessionState;
use crate::server::{live::worker::Worker, simulation::Tick};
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
    app.insert_resource(stop).add_systems(Last, poll);
    Ok(())
}

fn complete(
    worker: Option<bool>,
    transport: bool,
    state: SessionState,
) -> Result<bool, &'static str> {
    match worker {
        Some(false) => Err("host worker shutdown failed"),
        Some(true) => Ok(transport && state == SessionState::Closed),
        None => Ok(false),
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
    let Some(request) = stop.request.get().copied() else {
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
        match complete(
            worker.shutdown_complete(),
            stopped.contains(endpoint),
            *state.get(),
        ) {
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
        server::{app, sessions::Session},
    };
    use bevy::time::TimeUpdateStrategy;
    use lightyear::core::tick::TickDuration;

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
    fn operator_stop_requires_closed_session_transport_and_clean_worker() {
        use SessionState::{Closed, Open};
        assert_eq!(complete(Some(true), true, Closed), Ok(true));
        assert_eq!(complete(Some(true), true, Open), Ok(false));
        assert_eq!(complete(Some(true), false, Closed), Ok(false));
        assert_eq!(complete(None, true, Closed), Ok(false));
        assert!(complete(Some(false), true, Closed).is_err());
    }
}
