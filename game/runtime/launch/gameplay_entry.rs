//! Proposed Windows-only debug game fixture startup. No ordinary role fallback.
#![cfg(all(windows, debug_assertions, feature = "gameplay-trial"))]
#[path = "gameplay_files.rs"]
mod files;
#[path = "gameplay_fixture.rs"]
mod fixture;
#[path = "gameplay_native.rs"]
mod native;
#[path = "gameplay_wire.rs"]
mod wire;
#[cfg(feature = "server")]
use super::fixture_io_owner::FixtureIoOwner;
#[cfg(feature = "client")]
use crate::runtime::launch::gameplay::Proposal;
use crate::runtime::launch::{
    Launch,
    gameplay::{self, Mode},
};
use fixture::*;
use std::{
    ffi::{OsStr, OsString},
    path::{Path, PathBuf},
    sync::{
        Arc, OnceLock,
        atomic::Ordering,
    },
    thread,
    time::Duration,
};

fn env_id(name: &str) -> Result<u64, String> {
    std::env::var(name)
        .ok()
        .and_then(|v| v.parse::<u64>().ok())
        .filter(|v| *v > 0)
        .ok_or_else(|| "missing selected public capture identity".to_owned())
}
fn script(root: &Path, mode: Mode) -> PathBuf {
    root.join(match mode {
        Mode::Zero => "supplemental-gameplay-zero-A.txt",
        Mode::Impaired => "supplemental-gameplay-impaired-A.txt",
    })
}
fn logs(root: &Path, repo: &Path) -> Result<PathBuf, String> {
    let name = root.file_name().ok_or("managed run name missing")?;
    Ok(repo
        .join(".data/logs/experiences/movement/multiplayer")
        .join(name)
        .join("host.trace.jsonl.authority.jsonl"))
}
/// Verify independently opened fixed artifacts and actual logical capture context.
/// Public source identities are recorder identities, never OS process identifiers.
fn validate(
    record: SelectionRecord,
    root: &Path,
    repo: &Path,
    mode: Mode,
    host: bool,
    leases: &mut files::Leases,
) -> Result<Scope, String> {
    if record.proposal.mode != mode
        || record.scope.identity.run.get() != env_id("WRECKSHOP_LIVE_RUN_ID")?
        || record.scope.identity.session.get() != env_id("WRECKSHOP_LIVE_SESSION_ID")?
    {
        return Err("selected run/mode differs".into());
    }
    if host && record.scope.identity.host_process.get() != env_id("WRECKSHOP_LIVE_PROCESS_ID")? {
        return Err("selected Host recorder identity differs".into());
    }
    if record.scope.identity.host_process == record.scope.identity.worker_process {
        return Err("selected Host and worker aliases differ incorrectly".into());
    }
    let base = repo.join(".data/build/live/gameplay-trial");
    let host_path = base.join("server/wreckshop.exe");
    let client_path = base.join("client/wreckshop.exe");
    let actual_exe = std::env::current_exe().map_err(|_| "selected executable unavailable")?;
    if actual_exe
        != if host {
            host_path.clone()
        } else {
            client_path.clone()
        }
    {
        return Err("selected executable location differs".into());
    }
    let mut expected = record.scope;
    expected.project_schema = 3;
    expected.passive_b = true;
    expected.stage_sha256 = files::digest(&root.join("stage/stage.json"), leases)?;
    expected.host_sha256 = files::digest(&host_path, leases)?;
    expected.client_sha256 = files::digest(&client_path, leases)?;
    expected.incompatible_sha256 = files::digest(
        &base.join("client/wreckshop-client-incompatible.exe"),
        leases,
    )?;
    expected.worker_sha256 = files::digest(&base.join("server/wreckshop-worker.exe"), leases)?;
    expected.script_a_sha256 = files::digest(&script(root, mode), leases)?;
    files::native(&logs(root, repo)?, record.retained, leases)?;
    fixture::admit(record, expected, record.retained)
        .map_err(|_| "selected fixture does not match independent public observations")?;
    Ok(expected)
}

#[cfg(feature = "server")]
struct HostState {
    core: OnceLock<HostCallbacks>,
    error: OnceLock<&'static str>,
}
#[cfg(feature = "server")]
struct ManagedHost {
    state: Arc<HostState>,
    io: FixtureIoOwner,
}
#[cfg(feature = "server")]
impl ManagedHost {
    fn start(root: PathBuf, repo: PathBuf, mode: Mode) -> Result<Self, String> {
        let mut leases = files::Leases::new();
        leases.ancestors(&root.join("stage/movement"))?;
        for leaf in ["game-acceptance.bin", "game-acceptance.pending"] {
            match std::fs::symlink_metadata(root.join(leaf)) {
                Ok(_) => return Err("selected result already exists".into()),
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(_) => return Err("selected result state unavailable".into()),
            }
        }
        let state = Arc::new(HostState {
            core: OnceLock::new(),
            error: OnceLock::new(),
        });
        let s = state.clone();
        let io = FixtureIoOwner::start(
            move |c| {
                let result: Result<(), String> = (|| {
                    // Owned off-tick IO only; no authoritative update waits for this worker.
                    let bytes = loop {
                        if c.load(Ordering::Acquire) {
                            return Err("selected Host closed before selection".into());
                        }
                        match std::fs::symlink_metadata(root.join("game-selection.bin")) {
                            Ok(_) => {
                                break files::bytes(&root.join("game-selection.bin"), &mut leases)?;
                            }
                            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                                thread::sleep(Duration::from_millis(10))
                            }
                            Err(_) => return Err("selected data state unavailable".into()),
                        }
                    };
                    let record = wire::decode(&bytes, false)?.selection;
                    let expected = validate(record, &root, &repo, mode, true, &mut leases)?;
                    let core = HostCallbacks::new(expected);
                    core.supply(record, record.retained)
                        .map_err(|_| "selected source refused")?;
                    s.core
                        .set(core)
                        .map_err(|_| "selected source already admitted")?;
                    loop {
                        if let Some(observed) = s.core.get().and_then(HostCallbacks::observed) {
                            let output = wire::receipt_bytes(&bytes, observed)?;
                            files::publish(&root, &output)?;
                            return if matches!(observed.value, ResultValue::Accepted(_)) {
                                Ok(())
                            } else {
                                Err("actual selected Host result refused or mismatched".into())
                            };
                        }
                        if c.load(Ordering::Acquire) {
                            return Err("selected Host closed before actual result".into());
                        }
                        thread::sleep(Duration::from_millis(10));
                    }
                })();
                if result.is_err() {
                    let _ = s.error.set("managed selected data or result unavailable");
                }
                result
            },
            "selected data worker unavailable",
        )?;

        Ok(Self { state, io })
    }
    fn callbacks(
        &self,
    ) -> (
        impl FnMut() -> Result<Option<gameplay::ReviewedSelection>, &'static str>
        + Send
        + Sync
        + 'static,
        impl FnOnce(Result<gameplay::Bound, &'static str>) + Send + Sync + 'static,
    ) {
        let next = self.state.clone();
        let publish = self.state.clone();
        let mut consumed = false;
        (
            move || {
                if let Some(error) = next.error.get() {
                    return Err(*error);
                }
                if consumed {
                    return Err("selected fixture already consumed");
                }
                let Some(core) = next.core.get() else {
                    return Ok(None);
                };
                let result = core.next_selection()();
                if result.as_ref().is_ok_and(Option::is_some) {
                    consumed = true;
                }
                result
            },
            move |observed| {
                if let Some(core) = publish.core.get() {
                    core.publisher()(observed);
                }
            },
        )
    }
    fn finish(mut self) -> Result<(), String> {
        self.close()
    }
    fn close(&mut self) -> Result<(), String> {
        self.io.close()
    }
}
#[cfg(feature = "server")]
impl Drop for ManagedHost {
    fn drop(&mut self) {
        let _ = self.close();
    }
}

pub(crate) struct SelectedStartup(SelectedRole);
enum SelectedRole {
    #[cfg(feature = "server")]
    Host {
        config: super::ServerConfig,
        mode: Mode,
        managed: ManagedHost,
    },
    #[cfg(feature = "client")]
    Client {
        config: super::ClientConfig,
        role: gameplay::ClientRole,
        planned: Proposal,
        receipt: ReceiptRecord,
        expected: Scope,
        _leases: files::Leases,
    },
}
impl SelectedStartup {
    pub(crate) fn run(self) -> Result<(), String> {
        match self.0 {
            #[cfg(feature = "server")]
            SelectedRole::Host {
                config,
                mode,
                managed,
            } => {
                let (next, publish) = managed.callbacks();
                let app = gameplay::run_host(config, mode, next, publish);
                let closed = managed.finish();
                app.and(closed)
            }
            #[cfg(feature = "client")]
            SelectedRole::Client {
                config,
                role,
                planned,
                receipt,
                expected,
                _leases,
            } => {
                let result = gameplay::run_selected_client(
                    config,
                    role,
                    planned,
                    fixture::read_acceptance(Some(receipt), expected, planned),
                );
                drop(_leases);
                result
            }
        }
    }
}
/// ST29 calls before ordinary Launch::parse. No selector => exactly ordinary.
pub(crate) fn take_selected_startup(args: &[OsString]) -> Result<Option<SelectedStartup>, String> {
    if args.first().map(OsString::as_os_str) != Some(OsStr::new("--gameplay-fixture")) {
        return Ok(None);
    }
    if args.len() < 5 || args[3] != OsStr::new("--") {
        return Err("invalid selected game fixture operands".into());
    }
    let mode = Mode::parse(args[1].to_str().ok_or("invalid selected game mode")?)
        .map_err(str::to_owned)?;
    let role = args[2].to_str().ok_or("invalid selected game role")?;
    let launch = Launch::parse(&args[4..])?;
    let (root, repo) = files::workspace(mode)?;
    match (role, launch) {
        #[cfg(feature = "server")]
        ("Host", Launch::Host(config)) if config.experience == "movement" => {
            // The original config, including its existing private session location, is
            // passed straight through unchanged and is never read or recorded here.
            let managed = ManagedHost::start(root, repo, mode)?;
            Ok(Some(SelectedStartup(SelectedRole::Host {
                config,
                mode,
                managed,
            })))
        }
        #[cfg(feature = "client")]
        ("A" | "B", Launch::Join(config)) if config.experience == "movement" => {
            let selected_role = if role == "A" {
                gameplay::ClientRole::A
            } else {
                gameplay::ClientRole::B
            };
            if (role == "A" && config.script.as_deref() != Some(script(&root, mode).as_path()))
                || (role == "B" && config.script.is_some())
            {
                return Err("selected original A/passive B script differs".into());
            }
            let mut leases = files::Leases::new();
            leases.ancestors(&root.join("stage/movement"))?;
            match std::fs::symlink_metadata(root.join("game-acceptance.pending")) {
                Err(error) if error.kind() == std::io::ErrorKind::NotFound => {}
                _ => {
                    return Err(
                        "actual selected result publication is incomplete or unavailable".into(),
                    );
                }
            }
            let selection_bytes = files::bytes(&root.join("game-selection.bin"), &mut leases)?;
            let selection = wire::decode(&selection_bytes, false)?.selection;
            let expected = validate(selection, &root, &repo, mode, false, &mut leases)?;
            let actual = wire::decode(
                &files::bytes(&root.join("game-acceptance.bin"), &mut leases)?,
                true,
            )?;
            if actual.selection != selection {
                return Err("selected actual result and plan differ".into());
            }
            let receipt = wire::receipt(actual);
            fixture::accepted(Some(receipt), expected, selection.proposal)
                .map_err(|_| "selected actual Host acceptance refused")?;
            Ok(Some(SelectedStartup(SelectedRole::Client {
                config,
                role: selected_role,
                planned: selection.proposal,
                receipt,
                expected,
                _leases: leases,
            })))
        }
        _ => Err("selected game role and existing role command differ".into()),
    }
}
#[cfg(test)]
mod tests {
    use super::*;

    fn assert_ordinary(args: &[OsString]) {
        assert!(take_selected_startup(args).unwrap().is_none());
    }

    fn assert_refused(args: &[OsString]) {
        assert!(take_selected_startup(args).is_err());
    }

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_entry/client-ordinary-arguments-do-not-touch-managed-files.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_entry/server-ordinary-arguments-do-not-touch-managed-files.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_entry/incompatible-client-ordinary-arguments-do-not-touch-managed-files.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_entry/client-selected-malformed-or-unknown-mode-cannot-fall-back.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_entry/server-selected-malformed-or-unknown-mode-cannot-fall-back.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_entry/incompatible-client-selected-malformed-or-unknown-mode-cannot-fall-back.rs");
}
