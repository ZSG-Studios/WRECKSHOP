use std::{
    ffi::OsStr,
    fs::{self, File, OpenOptions},
    io::{self, Read, Write},
    net::SocketAddr,
    path::{Path, PathBuf},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
};

use bevy::{
    camera::NormalizedRenderTarget,
    prelude::*,
    render::{
        Render, RenderApp, RenderSystems,
        camera::ExtractedCamera,
        sync_world::MainEntity,
        view::{ViewTarget, window::ExtractedWindow},
    },
    window::{PrimaryWindow, RawHandleWrapper},
};

use crate::{runtime::launch::ClientConfig, shared::networking};

const SELECTOR: &str = "WRECKSHOP_PAIRED_READY";
const INVALID_SELECTION: &str = "invalid supervised paired client selection";
const MARKER_FAILURE: &str = "could not publish an original paired client marker";

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum SelectionKind {
    PendingA,
    EarlyMovementA,
    EarlyMovementB,
}

impl SelectionKind {
    fn parse(value: &str, scripted: bool) -> Option<Self> {
        match (value, scripted) {
            ("A", true) => Some(Self::PendingA),
            ("EarlyMovement:A", true) => Some(Self::EarlyMovementA),
            ("EarlyMovement:B", false) => Some(Self::EarlyMovementB),
            _ => None,
        }
    }

    fn role(self) -> &'static str {
        match self {
            Self::PendingA | Self::EarlyMovementA => "A",
            Self::EarlyMovementB => "B",
        }
    }

    #[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    fn layout_role(self) -> Option<super::rendering::SteadyRole> {
        use super::rendering::SteadyRole;
        match self {
            Self::PendingA => None,
            Self::EarlyMovementA => Some(SteadyRole::A),
            Self::EarlyMovementB => Some(SteadyRole::B),
        }
    }
}

pub(super) struct Selection {
    ready: PathBuf,
    release: PathBuf,
    connecting: PathBuf,
    marker: String,
    #[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    layout_role: Option<super::rendering::SteadyRole>,
}

impl Selection {
    pub(super) fn from_env(config: &ClientConfig, supervised: bool) -> Result<Option<Self>, String> {
        let Some(selected) = std::env::var_os(SELECTOR) else {
            return Ok(None);
        };
        let invalid = || INVALID_SELECTION.to_owned();
        if !cfg!(all(
            windows,
            not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))
        )) || !supervised
            || config.experience != "movement"
            || !config.connection_file.is_absolute()
        {
            return Err(invalid());
        }
        let selection_kind = selected
            .to_str()
            .and_then(|value| SelectionKind::parse(value, config.script.is_some()))
            .ok_or_else(invalid)?;
        let role = selection_kind.role();
        let trace = std::env::var_os("WRECKSHOP_LIVE_TRACE").ok_or_else(invalid)?;
        let trace = Path::new(&trace);
        let expected_name = format!("{role}.trace.jsonl");
        if !trace.is_absolute() || trace.file_name() != Some(OsStr::new(&expected_name)) {
            return Err(invalid());
        }
        let read_id = |name| {
            std::env::var(name)
                .ok()
                .and_then(|id| id.parse::<u64>().ok())
                .filter(|&id| id > 0)
                .ok_or_else(invalid)
        };
        let run = read_id("WRECKSHOP_LIVE_RUN_ID")?;
        let session = read_id("WRECKSHOP_LIVE_SESSION_ID")?;
        let capture = read_id("WRECKSHOP_LIVE_PROCESS_ID")?;
        if run != session || capture.checked_sub(session) != Some(if role == "A" { 2 } else { 3 }) {
            return Err(invalid());
        }
        let selection = Self {
            ready: marker_path(trace, ".ready"),
            release: marker_path(trace, ".release"),
            connecting: marker_path(trace, ".connecting"),
            marker: marker_text(run, session, role, capture, std::process::id()),
            #[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
            layout_role: selection_kind.layout_role(),
        };
        for path in [&selection.ready, &selection.release, &selection.connecting] {
            match fs::symlink_metadata(path) {
                Err(error) if error.kind() == io::ErrorKind::NotFound => {}
                _ => return Err("paired client markers must be absent at startup".into()),
            }
        }
        Ok(Some(selection))
    }

    #[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    pub(super) fn layout_role(&self) -> Option<super::rendering::SteadyRole> {
        self.layout_role
    }

    pub(super) fn install(self, app: &mut App, config: ClientConfig) -> Result<(), String> {
        let frame = SubmittedFrame::default();
        app.get_sub_app_mut(RenderApp)
            .ok_or("paired client requires a render app")?
            .insert_resource(frame.clone())
            .add_systems(
                Render,
                observe_primary_frame
                    .after(RenderSystems::Render)
                    .before(RenderSystems::Cleanup),
            );
        let entity = networking::prepare_deferred_client(app);
        app.insert_resource(frame)
            .insert_resource(Pending {
                selection: self,
                phase: Phase::WaitingForFrame,
                entity,
                server: config.server,
                connection_file: config.connection_file,
            })
            .add_systems(Update, advance.after(super::play::ClientPresentation));
        Ok(())
    }
}

fn marker_path(trace: &Path, suffix: &str) -> PathBuf {
    let mut path = trace.as_os_str().to_owned();
    path.push(suffix);
    path.into()
}

fn marker_text(run: u64, session: u64, role: &str, capture: u64, pid: u32) -> String {
    format!("v1 {run} {session} {role} 1 {capture} {pid}")
}

fn publish_marker(path: &Path, marker: &[u8]) -> io::Result<()> {
    let temporary = marker_path(path, ".tmp");
    // A new sibling file and an atomic, no-replacement link keep readers
    // from seeing a partial marker or this client overwriting an old one.
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&temporary)?;
    let written = file.write_all(marker);
    drop(file);
    let published = written.and_then(|()| fs::hard_link(&temporary, path));
    let cleaned = fs::remove_file(temporary);
    published.and(cleaned)
}

fn release_available(path: &Path, marker: &[u8]) -> Result<bool, &'static str> {
    let metadata = match fs::symlink_metadata(path) {
        Ok(metadata) if metadata.is_file() => metadata,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(false),
        _ => return Err("could not read the original paired client release"),
    };
    if metadata.len() != marker.len() as u64 {
        return Err("paired client release identity differs");
    }
    let mut bytes = Vec::new();
    File::open(path)
        .and_then(|file| file.take(marker.len() as u64 + 1).read_to_end(&mut bytes))
        .map_err(|_| "could not read the original paired client release")?;
    if bytes != marker {
        return Err("paired client release identity differs");
    }
    Ok(true)
}

#[derive(Resource, Clone, Default)]
struct SubmittedFrame(Arc<AtomicBool>);

fn observe_primary_frame(
    submitted: Res<SubmittedFrame>,
    primary: Query<(&MainEntity, &ExtractedWindow), With<PrimaryWindow>>,
    views: Query<(&ExtractedCamera, &ViewTarget)>,
) {
    if submitted.0.load(Ordering::Relaxed) {
        return;
    }
    let Ok((window, surface)) = primary.single() else {
        return;
    };
    // Extraction clears the prior view once the swapchain image was
    // consumed. A retained view without an image after Render is a
    // fresh submission, not just an extracted window or the first Update.
    if surface.swap_chain_texture_view.is_some()
        && surface.swap_chain_texture.is_none()
        && views.iter().any(|(camera, view)| {
            matches!(&camera.target, Some(NormalizedRenderTarget::Window(target)) if target.entity() == window.id())
                && camera
                    .physical_viewport_size
                    .is_some_and(|size| size.x > 0 && size.y > 0)
                && view.needs_present()
        })
    {
        submitted.0.store(true, Ordering::Release);
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Phase {
    WaitingForFrame,
    WaitingForRelease,
    Finished,
}

impl Phase {
    fn next(self, frame_ready: bool, released: bool) -> Result<Self, &'static str> {
        match self {
            Self::WaitingForFrame if released => {
                Err("paired client release arrived before readiness")
            }
            Self::WaitingForFrame if frame_ready => Ok(Self::WaitingForRelease),
            Self::WaitingForRelease if released && !frame_ready => {
                Err("paired client lost its drawable primary window before release")
            }
            Self::WaitingForRelease if released => Ok(Self::Finished),
            _ => Ok(self),
        }
    }
}

#[derive(Resource)]
struct Pending {
    selection: Selection,
    phase: Phase,
    entity: Entity,
    server: SocketAddr,
    connection_file: PathBuf,
}

fn advance(
    mut pending: ResMut<Pending>,
    submitted: Res<SubmittedFrame>,
    window: Query<&Window, (With<PrimaryWindow>, With<RawHandleWrapper>)>,
    mut exit: ResMut<Messages<AppExit>>,
    mut commands: Commands,
) {
    if pending.phase == Phase::Finished {
        return;
    }
    // The play schedule processes both OS close and the launcher quit first.
    // A local exit before connection need not set Leave's disconnect state.
    if !exit.is_empty() {
        pending.phase = Phase::Finished;
        return;
    }
    let drawable = window
        .single()
        .is_ok_and(|window| window.physical_width() > 0 && window.physical_height() > 0);
    let frame_ready = drawable && submitted.0.load(Ordering::Acquire);
    if let Err(error) = pending.advance(frame_ready, &mut commands) {
        eprintln!("{error}");
        pending.phase = Phase::Finished;
        exit.write(AppExit::error());
    }
}

impl Pending {
    fn advance(&mut self, frame_ready: bool, commands: &mut Commands) -> Result<(), String> {
        let marker = self.selection.marker.as_bytes();
        let release = release_available(&self.selection.release, marker)?;
        let next = self.phase.next(frame_ready, release)?;
        if next == self.phase {
            return Ok(());
        }
        self.phase = next;
        match next {
            Phase::WaitingForRelease => {
                publish_marker(&self.selection.ready, marker).map_err(|_| MARKER_FAILURE)?;
            }
            Phase::Finished => {
                let endpoint = super::prepare_endpoint(&self.connection_file, self.server)?;
                publish_marker(&self.selection.connecting, marker).map_err(|_| MARKER_FAILURE)?;
                networking::connect_prepared_client(commands, self.entity, self.server, endpoint);
            }
            Phase::WaitingForFrame => {}
        }
        Ok(())
    }
}

#[cfg(all(
    test,
    not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))
))]
mod tests {
    use super::*;

    include!("cases/paired_ready/marker_binds_original_attempt_and_preserves_trace_suffix.rs");
    include!("cases/paired_ready/only_a_ready_client_can_consume_release_once.rs");
    include!("cases/paired_ready/local_exit_precedes_paired_release.rs");
    include!("cases/paired_ready/paired_selection_binds_mode_role_and_layout.rs");
}
