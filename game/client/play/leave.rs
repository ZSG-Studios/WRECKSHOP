use super::{ViewAction, ViewState, session::Session};
use bevy::{
    ecs::query::QuerySingleError,
    prelude::*,
    window::{PrimaryWindow, RequestRedraw, WindowCloseRequested},
};
use lightyear::prelude::{
    Connected, Connecting, Disconnect, Disconnected, DisconnectedReason, client::NetcodeClient,
};
use std::{
    env,
    path::PathBuf,
    sync::{
        Mutex,
        mpsc::{self, Receiver, RecvTimeoutError, Sender, TryRecvError},
    },
    thread,
    time::{Duration, Instant},
};

const QUIT_FILE: &str = "WRECKSHOP_CLIENT_QUIT_FILE";
const DISCONNECT_LIMIT: Duration = Duration::from_secs(4);

#[derive(Resource, Default)]
pub(super) struct Leave {
    request: Option<Pending>,
}

impl Leave {
    pub(super) fn begun(&self) -> bool {
        self.request.is_some()
    }
}

struct Pending {
    endpoint: Entity,
    scope: &'static str,
    epoch: Option<u64>,
    started: Instant,
}

#[derive(Resource)]
struct QuitMarker {
    received: Mutex<Receiver<Result<(), String>>>,
    _stop: Sender<()>,
}

pub(in crate::client) fn configure(app: &mut App) -> Result<(), String> {
    let Some(path) = env::var_os(QUIT_FILE).map(PathBuf::from) else {
        return Ok(());
    };
    match path.try_exists() {
        Ok(false) => {}
        Ok(true) => return Err("client quit marker must be absent at startup".into()),
        Err(_) => return Err("could not check the client quit marker".into()),
    }
    let (send, received) = mpsc::channel();
    let (stop, stopped) = mpsc::channel();
    thread::Builder::new()
        .name("wreckshop-client-quit-marker".into())
        .spawn(move || {
            while let Err(RecvTimeoutError::Timeout) =
                stopped.recv_timeout(Duration::from_millis(100))
            {
                match path.try_exists() {
                    Ok(false) => continue,
                    Ok(true) => {
                        let _ = send.send(Ok(()));
                    }
                    Err(_) => {
                        let _ = send.send(Err("client quit marker check failed".into()));
                    }
                }
                break;
            }
        })
        .map_err(|error| format!("could not start client quit marker watcher: {error}"))?;
    app.insert_resource(QuitMarker {
        received: Mutex::new(received),
        _stop: stop,
    });
    Ok(())
}

pub(super) fn install(app: &mut App) {
    app.init_resource::<Leave>()
        .add_systems(PreUpdate, collect)
        .add_systems(Last, finish);
}

fn collect(
    marker: Option<ResMut<QuitMarker>>,
    primary: Query<Entity, With<PrimaryWindow>>,
    mut close: ResMut<Messages<WindowCloseRequested>>,
    mut actions: MessageWriter<ViewAction>,
    mut exit: MessageWriter<AppExit>,
) {
    if !close.is_empty()
        && let Ok(window) = primary.single()
    {
        let requests: Vec<_> = close.drain().collect();
        for request in requests {
            if request.window == window {
                actions.write(ViewAction::Quit);
            } else {
                close.write(request);
            }
        }
    }
    let Some(mut marker) = marker else { return };
    let receiver = marker.received.get_mut().expect("quit-marker receiver");
    match receiver.try_recv() {
        Ok(Ok(())) => {
            actions.write(ViewAction::Quit);
        }
        Ok(Err(error)) => {
            eprintln!("client_leave phase=failed reason={error:?}");
            exit.write(AppExit::error());
        }
        Err(TryRecvError::Empty | TryRecvError::Disconnected) => {}
    }
}

pub(super) fn request(
    mut actions: MessageReader<ViewAction>,
    mut leave: ResMut<Leave>,
    session: Res<Session>,
    mut view: ResMut<ViewState>,
    endpoint: Query<
        (Entity, Has<Connecting>),
        (With<NetcodeClient>, Or<(With<Connected>, With<Connecting>)>),
    >,
    mut commands: Commands,
    mut exit: MessageWriter<AppExit>,
) {
    let requested = actions
        .read()
        .filter(|action| matches!(action, ViewAction::Quit))
        .count()
        > 0;
    if leave.begun() || !requested {
        return;
    }
    let (endpoint, connecting) = match endpoint.single() {
        Ok(endpoint) => endpoint,
        Err(QuerySingleError::NoEntities(_)) if session.epoch.is_none() => {
            println!("client_leave phase=local_exit scope=no_session epoch=none");
            exit.write(AppExit::Success);
            return;
        }
        Err(error) => {
            let reason = match error {
                QuerySingleError::NoEntities(_) => "no_connected_endpoint",
                QuerySingleError::MultipleEntities(_) => "multiple_active_endpoints",
            };
            eprintln!("client_leave phase=failed reason={reason}");
            exit.write(AppExit::error());
            return;
        }
    };
    let scope = if connecting {
        "pending_connection"
    } else {
        "local"
    };
    let epoch = session.epoch;
    println!(
        "client_leave phase=requested scope={scope} epoch={} tick={}",
        optional_id(epoch),
        optional_id(session.confirmed_tick()),
    );
    leave.request = Some(Pending {
        endpoint,
        scope,
        epoch,
        started: Instant::now(),
    });
    view.status = "Leaving movement session".into();
    commands.trigger(Disconnect::from(endpoint));
}

fn finish(
    leave: Res<Leave>,
    connections: Query<
        &Disconnected,
        (With<NetcodeClient>, Without<Connected>, Without<Connecting>),
    >,
    mut redraw: MessageWriter<RequestRedraw>,
    mut exit: MessageWriter<AppExit>,
) {
    let Some(request) = &leave.request else {
        return;
    };
    if connections
        .get(request.endpoint)
        .is_ok_and(|disconnected| {
            matches!(&disconnected.reason, DisconnectedReason::UserRequested(_))
        })
    {
        // Last follows the transport's PostUpdate send opportunity. This is
        // local state, and the authority must separately observe retirement.
        println!(
            "client_leave phase=disconnected scope={} epoch={}",
            request.scope,
            optional_id(request.epoch),
        );
        exit.write(AppExit::Success);
    } else if request.started.elapsed() >= DISCONNECT_LIMIT {
        eprintln!(
            "client_leave phase=failed reason=disconnect_timeout epoch={}",
            optional_id(request.epoch),
        );
        exit.write(AppExit::error());
    } else {
        redraw.write(RequestRedraw);
    }
}

fn optional_id(value: Option<u64>) -> String {
    value.map_or_else(|| "none".into(), |id| id.to_string())
}


#[cfg(test)]
mod tests {
    use super::*;
    use lightyear::prelude::{
        Authentication, PeerId, RemoteId,
        client::{Connect, NetcodeClientPlugin, NetcodeConfig},
    };

    fn assert_disconnect_before_success(epoch: Option<u64>, scope: &str) {
        let mut app = App::new();
        let mut session = Session::default();
        session.epoch = epoch;
        app.add_plugins(NetcodeClientPlugin)
            .init_resource::<Time<Real>>()
            .init_resource::<ViewState>()
            .add_message::<ViewAction>()
            .add_message::<WindowCloseRequested>()
            .add_message::<RequestRedraw>()
            .insert_resource(session)
            .add_systems(Update, request);
        install(&mut app);

        let world = app.world_mut();
        let window = world.spawn(PrimaryWindow).id();
        let endpoint = world
            .spawn(NetcodeClient::new(Authentication::None, NetcodeConfig::default()).unwrap())
            .id();
        world.trigger(Connect::from(endpoint));
        world.flush();
        assert!(world.get::<Connecting>(endpoint).is_some());
        assert!(world.get::<NetcodeClient>(endpoint).unwrap().inner.is_pending());
        if epoch.is_some() {
            // Model the state delivered by the transport. The disconnect
            // below still goes through the real NetcodeClient observer.
            world.entity_mut(endpoint).insert((RemoteId(PeerId::Server), Connected));
            world.flush();
            assert!(world.get::<Connected>(endpoint).is_some());
            assert!(world.get::<Connecting>(endpoint).is_none());
        }
        assert!(world.get::<Disconnected>(endpoint).is_none());

        world.resource_mut::<Messages<WindowCloseRequested>>()
            .write(WindowCloseRequested { window });
        world.run_schedule(PreUpdate);
        world.run_schedule(Update);
        let pending = world.resource::<Leave>().request.as_ref().unwrap();
        assert_eq!((pending.endpoint, pending.scope, pending.epoch), (endpoint, scope, epoch));

        world.run_schedule(PostUpdate);
        assert!(world.get::<NetcodeClient>(endpoint).unwrap().inner.is_disconnected());
        assert_eq!(
            world.get::<Disconnected>(endpoint).map(|state| &state.reason),
            Some(&DisconnectedReason::UserRequested(None)),
        );
        assert!(world.get::<Connecting>(endpoint).is_none());
        assert!(world.get::<Connected>(endpoint).is_none());
        assert!(world.resource::<Messages<AppExit>>().is_empty());

        world.run_schedule(Last);
        assert_eq!(app.should_exit(), Some(AppExit::Success));
    }

    include!("cases/leave/connecting_close_disconnects_before_successful_exit.rs");
    include!("cases/leave/connected_close_disconnects_bound_epoch_before_successful_exit.rs");
}
