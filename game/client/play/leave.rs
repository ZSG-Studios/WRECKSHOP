use super::{ViewAction, ViewState, session::Session};
use bevy::{
    prelude::*,
    window::{PrimaryWindow, RequestRedraw, WindowCloseRequested},
};
use lightyear::prelude::{
    Connected, Disconnect, Disconnected, DisconnectedReason, client::NetcodeClient,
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
    endpoint: Query<Entity, (With<Connected>, With<NetcodeClient>)>,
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
    let Ok(endpoint) = endpoint.single() else {
        if session.epoch.is_some() {
            eprintln!("client_leave phase=failed reason=no_connected_endpoint");
            exit.write(AppExit::error());
        } else {
            println!("client_leave phase=local_exit scope=no_session epoch=none");
            exit.write(AppExit::Success);
        }
        return;
    };
    let epoch = session.epoch;
    println!(
        "client_leave phase=requested scope=local epoch={} tick={}",
        optional_id(epoch),
        optional_id(session.confirmed_tick()),
    );
    leave.request = Some(Pending {
        endpoint,
        epoch,
        started: Instant::now(),
    });
    view.status = "Leaving movement session".into();
    commands.trigger(Disconnect::from(endpoint));
}

fn finish(
    leave: Res<Leave>,
    connections: Query<(&Disconnected, Has<Connected>), With<NetcodeClient>>,
    mut redraw: MessageWriter<RequestRedraw>,
    mut exit: MessageWriter<AppExit>,
) {
    let Some(request) = &leave.request else {
        return;
    };
    if connections
        .get(request.endpoint)
        .is_ok_and(|(disconnected, connected)| {
            !connected && matches!(&disconnected.reason, DisconnectedReason::UserRequested(_))
        })
    {
        // Last follows the transport's PostUpdate send opportunity. This is
        // local state, and the authority must separately observe retirement.
        println!(
            "client_leave phase=disconnected scope=local epoch={}",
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
