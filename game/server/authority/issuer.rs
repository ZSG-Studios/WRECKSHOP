//! Local-only development issuance. No key is returned to the launcher.
pub(in crate::server) use super::protocol_diagnostics::IssuedAttempts;
use crate::shared::networking::connection::ServerCredentials;
use std::{
    io::{self, Write},
    path::{Path, PathBuf},
    process::{Command, Stdio},
    sync::mpsc::{self, Sender},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

const ISSUES: usize = 8;
enum State {
    Direct(ServerCredentials),
    Running {
        stop: Sender<()>,
        /// The middle value names why the thread stopped early, if it did.
        join: JoinHandle<(ServerCredentials, Option<&'static str>, bool)>,
        file_stop: Option<super::control_files::Stop>,
    },
}
pub(in crate::server) struct LocalIssuer {
    state: Option<State>,
}
impl LocalIssuer {
    /// A startup failure removes the provisioned credential files. Control
    /// files with unresolved ownership stay preserved.
    pub(in crate::server) fn start(
        directory: &Path,
        mut credentials: ServerCredentials,
        controls: Option<super::controls::Bridge>,
        associations: super::protocol_diagnostics::IssuedAttempts,
    ) -> Result<Self, String> {
        match Self::launch(directory, &credentials, controls) {
            Ok(None) => Ok(Self {
                state: Some(State::Direct(credentials)),
            }),
            Ok(Some((directory, controls))) => {
                Self::run(directory, credentials, controls, associations)
            }
            Err(error) => Err(match credentials.cleanup() {
                Ok(()) => error,
                Err(_) => format!("{error}; live credential cleanup also failed"),
            }),
        }
    }
    /// `None` when this session has no local issuer.
    fn launch(
        directory: &Path,
        credentials: &ServerCredentials,
        mut controls: Option<super::controls::Bridge>,
    ) -> Result<Option<(PathBuf, Option<super::controls::Bridge>)>, String> {
        let directory = std::path::absolute(directory).map_err(|_| "invalid issuer directory")?;
        let config = directory.join("issuer.toml");
        match std::fs::symlink_metadata(&config) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => {
                return Ok(None);
            }
            Err(_) => return Err("could not inspect local issuer configuration".into()),
            Ok(_) => (),
        }
        #[derive(serde::Deserialize)]
        #[serde(deny_unknown_fields)]
        struct Config {
            version: u32,
            #[serde(default)]
            qualification: bool,
        }
        let bytes = read_private(&config).map_err(|_| "private issuer configuration refused")?;
        let config: Config = toml::from_str(
            std::str::from_utf8(&bytes).map_err(|_| "invalid issuer configuration")?,
        )
        .map_err(|_| "invalid issuer configuration")?;
        if config.version != 1
            || !credentials.endpoint().ip().is_loopback()
            || config.qualification != controls.is_some()
        {
            return Err("local issuer requires version 1 and loopback".into());
        }
        if let Some(control) = controls.as_mut() {
            control
                .prepare_files(&directory)
                .map_err(|_| "could not prepare local control files; private state preserved")?;
        }
        Ok(Some((directory, controls)))
    }
    fn run(
        directory: PathBuf,
        mut credentials: ServerCredentials,
        mut controls: Option<super::controls::Bridge>,
        associations: super::protocol_diagnostics::IssuedAttempts,
    ) -> Result<Self, String> {
        let file_stop = controls.as_ref().and_then(|control| control.file_stop());
        let (stop, receive) = mpsc::channel();
        // Hand the credentials over only once the thread exists.
        let (hand_over, handed) = mpsc::channel::<ServerCredentials>();
        let join = thread::Builder::new()
            .name("development-issuer".into())
            .spawn(move || {
                let mut credentials = handed.recv().expect("issuer credentials");
                let mut ordinal = [0u32; 2];
                let mut next = 1;
                let failure = loop {
                    match receive.try_recv() {
                        Ok(()) | Err(mpsc::TryRecvError::Disconnected) => {
                            break None;
                        }
                        Err(mpsc::TryRecvError::Empty) => (),
                    }
                    if let Some(control) = controls.as_mut() {
                        if control.poll(&directory).is_err() {
                            break Some("local control poll failed");
                        }
                    }
                    if next <= ISSUES {
                        let request = directory.join(format!("issue-{next}.request"));
                        match std::fs::symlink_metadata(&request) {
                            Err(error) if error.kind() == io::ErrorKind::NotFound => (),
                            Err(_) => break Some("ticket request could not be inspected"),
                            Ok(_) => {
                                if issue(
                                    &directory,
                                    next,
                                    &mut ordinal,
                                    &mut credentials,
                                    &associations,
                                )
                                .is_err()
                                {
                                    break Some("ticket request refused");
                                }
                                next += 1;
                            }
                        }
                    }
                    thread::sleep(Duration::from_millis(20));
                };
                // Report now; `finish` only runs when the Host ends.
                if let Some(reason) = failure {
                    eprintln!("development ticket issuer stopped: {reason}");
                }
                let files_closed = controls
                    .as_mut()
                    .is_none_or(|control| control.close_files().is_ok());
                (credentials, failure, files_closed)
            })
            .map_err(|_| match credentials.cleanup() {
                Ok(()) => "could not start local issuer",
                Err(_) => "could not start local issuer; live credential cleanup also failed",
            })?;
        // The receiver is alive: the thread blocks on it before anything else.
        hand_over
            .send(credentials)
            .map_err(|_| "local issuer stopped unexpectedly; private state preserved")?;
        Ok(Self {
            state: Some(State::Running {
                stop,
                join,
                file_stop,
            }),
        })
    }
    pub(in crate::server) fn finish(mut self) -> Result<(), String> {
        let (mut credentials, failure, files_closed) =
            match self.state.take().expect("single issuer finish") {
                State::Direct(credentials) => (credentials, None, true),
                State::Running { stop, join, .. } => {
                    let _ = stop.send(());
                    join.join()
                        .map_err(|_| "local issuer stopped unexpectedly; private state preserved")?
                }
            };
        if !files_closed {
            return Err(
                "control file helper completion unresolved; private state preserved".into(),
            );
        }
        finish_outcome(failure, credentials.cleanup().is_ok())
    }
}
/// A refused cleanup is named even when the issuer had already stopped, because
/// credential files can remain.
fn finish_outcome(failure: Option<&str>, clean: bool) -> Result<(), String> {
    let cleanup = "private credential cleanup refused";
    match (failure, clean) {
        (None, true) => Ok(()),
        (None, false) => Err(format!("{cleanup}; diagnostics preserved")),
        (Some(reason), true) => Err(format!(
            "local issuer stopped: {reason}; diagnostics preserved"
        )),
        (Some(reason), false) => Err(format!(
            "local issuer stopped: {reason}; {cleanup}; diagnostics preserved"
        )),
    }
}
impl Drop for LocalIssuer {
    fn drop(&mut self) {
        if let Some(State::Running {
            stop, file_stop, ..
        }) = &self.state
        {
            let _ = stop.send(());
            if let Some(files) = file_stop {
                if files.abort().is_err() {
                    eprintln!(
                        "owned control file helper completion unresolved; private state preserved"
                    );
                }
            }
        }
    }
}
fn issue(
    directory: &Path,
    next: usize,
    ordinal: &mut [u32; 2],
    credentials: &mut ServerCredentials,
    associations: &super::protocol_diagnostics::IssuedAttempts,
) -> io::Result<()> {
    #[derive(serde::Deserialize)]
    #[serde(deny_unknown_fields)]
    struct Request {
        player: u64,
        ordinal: u32,
        #[serde(default)]
        evidence_id: Option<String>,
    }
    let bytes = read_private(&directory.join(format!("issue-{next}.request")))?;
    let request: Request = toml::from_str(std::str::from_utf8(&bytes).map_err(|_| invalid())?)
        .map_err(|_| invalid())?;
    let player = match request.player {
        1 => 0,
        2 => 1,
        _ => return Err(invalid()),
    };
    if request.ordinal != ordinal[player] + 1 || request.ordinal > 4 {
        return Err(invalid());
    }
    if request
        .evidence_id
        .as_deref()
        .is_some_and(|id| !super::protocol_diagnostics::valid_id(id))
    {
        return Err(invalid());
    }
    let attempt = credentials.issue(
        request.player,
        &directory.join(format!("issued-{next}.token")),
    )?;
    if let Some(id) = request.evidence_id.as_deref() {
        if !associations.record(attempt, request.player, request.ordinal, id) {
            return Err(invalid());
        }
    }
    ordinal[player] = request.ordinal;
    Ok(())
}
fn invalid() -> io::Error {
    io::Error::other("private issuer operation refused")
}

// Use the pinned native current-user backend, with the same 4 KiB and
// ten-second bound. This runs outside Bevy and never on the fixed tick thread.
fn operation(path: &Path, mode: &str, bytes: &[u8]) -> io::Result<Vec<u8>> {
    crate::shared::networking::connection::private_process::operation(path, mode, bytes)
}
pub(in crate::server) fn read_policy(path: &Path) -> Result<String, String> {
    let bytes = read_private(path).map_err(|_| "private session policy refused")?;
    String::from_utf8(bytes).map_err(|_| "session policy is not UTF-8".into())
}

pub(super) fn read_private(path: &Path) -> io::Result<Vec<u8>> {
    operation(path, "read", &[])
}
pub(super) fn write_private(path: &Path, bytes: &[u8]) -> io::Result<()> {
    if bytes.len() > 4096 {
        return Err(invalid());
    }
    operation(path, "write", bytes).map(|_| ())
}
pub(super) fn qualification_enabled(directory: &Path) -> Result<bool, String> {
    let path = directory.join("issuer.toml");
    match std::fs::symlink_metadata(&path) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(false),
        Err(_) => return Err("private qualification configuration unavailable".into()),
        Ok(_) => (),
    }
    #[derive(serde::Deserialize)]
    #[serde(deny_unknown_fields)]
    struct Config {
        version: u32,
        #[serde(default)]
        qualification: bool,
    }
    let bytes = read_private(&path).map_err(|_| "private qualification configuration refused")?;
    let config: Config =
        toml::from_str(std::str::from_utf8(&bytes).map_err(|_| "invalid qualification encoding")?)
            .map_err(|_| "invalid qualification configuration")?;
    if config.version != 1 {
        return Err("unsupported private qualification configuration".into());
    }
    Ok(config.qualification)
}

#[cfg(test)]
include!("cases/issuer/refused_issuer_setup_removes_credential_files.rs");
#[cfg(test)]
include!("cases/issuer/stopped_issuer_names_its_cause.rs");
#[cfg(test)]
include!("cases/issuer/stopped_issuer_reports_refused_cleanup.rs");
