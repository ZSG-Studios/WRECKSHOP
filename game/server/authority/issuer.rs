//! Local-only development issuance. No key is returned to the launcher.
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
        join: JoinHandle<(ServerCredentials, bool)>,
    },
}
pub(in crate::server) struct LocalIssuer {
    state: Option<State>,
}
impl LocalIssuer {
    pub(in crate::server) fn start(
        directory: &Path,
        credentials: ServerCredentials,
        mut controls: Option<super::controls::Bridge>,
    ) -> Result<Self, String> {
        let directory = std::path::absolute(directory).map_err(|_| "invalid issuer directory")?;
        let config = directory.join("issuer.toml");
        match std::fs::symlink_metadata(&config) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => {
                return Ok(Self {
                    state: Some(State::Direct(credentials)),
                });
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
        let (stop, receive) = mpsc::channel();
        let join = thread::Builder::new()
            .name("development-issuer".into())
            .spawn(move || {
                let mut credentials = credentials;
                let mut ordinal = [0u32; 2];
                let mut next = 1;
                loop {
                    match receive.try_recv() {
                        Ok(()) | Err(mpsc::TryRecvError::Disconnected) => {
                            return (credentials, true);
                        }
                        Err(mpsc::TryRecvError::Empty) => (),
                    }
                    if let Some(control) = controls.as_mut() {
                        if control.poll(&directory).is_err() {
                            return (credentials, false);
                        }
                    }
                    if next <= ISSUES {
                        let request = directory.join(format!("issue-{next}.request"));
                        match std::fs::symlink_metadata(&request) {
                            Err(error) if error.kind() == io::ErrorKind::NotFound => (),
                            Err(_) => return (credentials, false),
                            Ok(_) => {
                                if issue(&directory, next, &mut ordinal, &mut credentials).is_err()
                                {
                                    eprintln!("development ticket issuer refused a request");
                                    return (credentials, false);
                                }
                                next += 1;
                            }
                        }
                    }
                    thread::sleep(Duration::from_millis(20));
                }
            })
            .map_err(|_| "could not start local issuer; private state preserved")?;
        Ok(Self {
            state: Some(State::Running { stop, join }),
        })
    }
    pub(in crate::server) fn finish(mut self) -> Result<(), String> {
        let (mut credentials, valid) = match self.state.take().expect("single issuer finish") {
            State::Direct(credentials) => (credentials, true),
            State::Running { stop, join } => {
                let _ = stop.send(());
                join.join()
                    .map_err(|_| "local issuer stopped unexpectedly; private state preserved")?
            }
        };
        let clean = credentials.cleanup().is_ok();
        if valid && clean {
            Ok(())
        } else {
            Err("local issuer or private cleanup refused; diagnostics preserved".into())
        }
    }
}
impl Drop for LocalIssuer {
    fn drop(&mut self) {
        if let Some(State::Running { stop, .. }) = &self.state {
            let _ = stop.send(());
        }
    }
}
fn issue(
    directory: &Path,
    next: usize,
    ordinal: &mut [u32; 2],
    credentials: &mut ServerCredentials,
) -> io::Result<()> {
    #[derive(serde::Deserialize)]
    #[serde(deny_unknown_fields)]
    struct Request {
        player: u64,
        ordinal: u32,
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
    credentials.issue(
        request.player,
        &directory.join(format!("issued-{next}.token")),
    )?;
    ordinal[player] = request.ordinal;
    Ok(())
}
fn invalid() -> io::Error {
    io::Error::other("private issuer operation refused")
}

// Reuse the exact DB1 protected current-user backend, with the same 4 KiB and
// ten-second bound. This runs outside Bevy and never on the fixed tick thread.
#[cfg(windows)]
fn operation(path: &Path, mode: &str, bytes: &[u8]) -> io::Result<Vec<u8>> {
    use std::os::windows::{fs::MetadataExt, process::CommandExt};
    if !path.is_absolute()
        || path
            .components()
            .any(|part| matches!(part, std::path::Component::ParentDir))
    {
        return Err(invalid());
    }
    let mut ancestors: Vec<_> = path.ancestors().collect();
    ancestors.reverse();
    for ancestor in ancestors {
        if mode == "write" && ancestor == path {
            continue;
        }
        let metadata = std::fs::symlink_metadata(ancestor)?;
        if metadata.file_attributes() & 0x400 != 0 || metadata.file_type().is_symlink() {
            return Err(invalid());
        }
    }
    let executable = PathBuf::from(std::env::var_os("SystemRoot").ok_or_else(invalid)?)
        .join("System32/WindowsPowerShell/v1.0/powershell.exe");
    let mut child = Command::new(executable)
        .args([
            "-NoProfile",
            "-NonInteractive",
            "-Command",
            include_str!("../../shared/networking/connection/private-files.ps1"),
        ])
        .env("WRECKSHOP_PRIVATE_PATH", path)
        .env("WRECKSHOP_PRIVATE_MODE", mode)
        .creation_flags(0x08000000)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    if let Some(mut input) = child.stdin.take() {
        input.write_all(bytes)?;
    }
    let deadline = Instant::now() + Duration::from_secs(10);
    while child.try_wait()?.is_none() {
        if Instant::now() >= deadline {
            let _ = child.kill();
            let _ = child.wait();
            return Err(invalid());
        }
        thread::sleep(Duration::from_millis(10));
    }
    let output = child.wait_with_output()?;
    if !output.status.success() || output.stdout.len() > 4096 {
        return Err(invalid());
    }
    Ok(output.stdout)
}
#[cfg(not(windows))]
fn operation(_: &Path, _: &str, _: &[u8]) -> io::Result<Vec<u8>> {
    Err(invalid())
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
