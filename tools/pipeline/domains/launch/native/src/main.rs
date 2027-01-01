//! One supervisor per actual invocation. Never accept a shell command, process
//! ID to terminate, or a path to an existing receipt.
mod streams;
#[cfg(target_os = "windows")]
mod steady_initial;
#[cfg(target_os = "windows")]
mod steady_initial_protocol;
mod lifecycle;
#[cfg(test)]
#[path = "cases/pin_publication.rs"]
mod pin_publication;
#[cfg(test)]
#[path = "cases/observation_failure.rs"]
mod observation_failure;
#[cfg(all(test, target_os = "windows"))]
#[path = "cases/windows_census.rs"]
mod windows_census;
#[cfg(target_os = "windows")]
mod contact_clock;
#[cfg(target_os = "windows")]
mod hold;
#[cfg(all(test, target_os = "windows"))]
#[path = "cases/hold_custody.rs"]
mod hold_custody;
use lifecycle::Lifecycle;
use streams::Streams;
use std::env;
use std::fs::File;
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::thread;
use std::time::{Duration, Instant};

#[cfg(target_os = "windows")]
#[path = "../../../../backends/windows/launch.rs"]
mod platform;
#[cfg(target_os = "linux")]
#[path = "../../../../backends/linux/launch.rs"]
mod platform;
#[cfg(target_os = "macos")]
#[path = "../../../../backends/macos/launch.rs"]
mod platform;
#[cfg(unix)]
mod group;

pub struct Census {
    pub started: usize,
    pub complete: bool,
    pub remaining: Vec<String>,
}

fn new_file(path: &Path) -> io::Result<File> {
    File::options().write(true).create_new(true).open(path)
}

fn record(dir: &Path, file: &str, content: &str) -> io::Result<()> {
    record_with(dir, file, |output| writeln!(output, "{content}"))
}

fn record_with(
    dir: &Path,
    file: &str,
    write: impl FnOnce(&mut File) -> io::Result<()>,
) -> io::Result<()> {
    // The caller observes running and exit markers while this process is live.
    // Link a closed file into place to publish all bytes at once without replacing
    // an existing record. Unsupported filesystems must report the failure.
    let pending = dir.join(format!(".{file}.{}.pending", std::process::id()));
    let mut output = new_file(&pending)?;
    write(&mut output)?;
    output.sync_all()?;
    drop(output);
    if let Err(first) = std::fs::hard_link(&pending, dir.join(file)) {
        if std::fs::remove_file(&pending).is_err() {
            eprintln!("unpublished record cleanup incomplete");
        }
        return Err(first);
    }
    if std::fs::remove_file(pending).is_err() {
        // The destination is complete and must not be retried or overwritten.
        eprintln!("record committed, pending-name cleanup incomplete");
    }
    Ok(())
}

fn string(value: &str) -> String {
    let mut encoded = String::from("\"");
    for c in value.chars() {
        match c {
            '\\' => encoded.push_str("\\\\"),
            '"' => encoded.push_str("\\\""),
            c if c.is_control() => encoded.push_str(&format!("\\u{:04x}", c as u32)),
            c => encoded.push(c),
        }
    }
    encoded.push('"');
    encoded
}

// These real child/grandchild controls exercise output inheritance and cleanup
// without any command interpreter or installed scripting runtime.
fn control(kind: &str, dir: &Path) -> io::Result<()> {
    let role = match kind {
        "leftover-grandchild" => "leftover-process",
        "leftover-process" => "hold",
        "extra-process" => "finish",
        "finish" => return Ok(()),
        "hold" => {
            record(dir, "held.pid", &std::process::id().to_string())?;
            thread::sleep(Duration::from_secs(60));
            return Ok(());
        }
        _ => return Err(io::Error::other("unknown tree control")),
    };
    let mut command = Command::new(env::current_exe()?);
    command.arg("control").arg(role).arg(dir);
    platform::hide(&mut command);
    let mut child = command.spawn()?;
    if role == "hold" {
        let start = Instant::now();
        while !std::fs::read_to_string(dir.join("held.pid")).is_ok_and(|value| value.trim() == child.id().to_string()) {
            if child.try_wait()?.is_some() || start.elapsed() >= Duration::from_secs(5) {
                return Err(io::Error::other("control child unavailable"));
            }
            thread::sleep(Duration::from_millis(10));
        }
        // Record actual launches even if the intermediate process has exited.
        record(dir, "middle.pid", &std::process::id().to_string())?;
    } else if !child.wait()?.success() {
        return Err(io::Error::other("control child failed"));
    } else if role == "finish" {
        record(dir, "extra.pid", &child.id().to_string())?;
    }
    Ok(())
}

struct Terminal {
    code: i32,
    timed_out: bool,
    cancelled: bool,
    census: Census,
    held: bool,
}

fn cancelled(dir: &Path, parent: u32) -> bool {
    dir.join("cancel").try_exists().unwrap_or(true) || !platform::parent_running(parent)
}

fn observe(tree: &mut platform::Tree, dir: &Path, deadline: Instant, parent: u32,
           logs: &mut Streams, live: bool, capture: &str, lifecycle: &mut Option<Lifecycle>) -> io::Result<Terminal> {
    let cancelled = || crate::cancelled(dir, parent);
    let (code, timed_out, interrupted) = loop {
        if let Some(code) = tree.poll()? {
            let expired = Instant::now() >= deadline;
            #[cfg(target_os = "windows")]
            let times = if live {
                // Bind the first supervisor observation of the real child exit
                // to the existing marker, before inspecting its UTC metadata.
                let qpc = contact_clock::sample().ok();
                let mut times = tree.observed_utc_times()
                    .map(|(started, exited, birth, end)| format!(
                        r#","startedAt":"{started}","exitedAt":"{exited}","birthId":"{birth}","exitTime":"{end}""#))
                    .unwrap_or_default();
                if let Some((hz, observed)) = qpc {
                    times.push_str(&format!(r#","exitObservedQpc":{observed},"exitQpcHz":{hz}"#));
                }
                times
            } else {
                String::new()
            };
            #[cfg(not(target_os = "windows"))]
            let times = "";
            record(dir, "exit.json", &format!(
                r#"{{"schema":1,"capture":"{capture}","pid":{},"code":{code}{times}}}"#, tree.pid()))?;
            if let Some(control) = lifecycle { control.observe_exit(tree, capture)?; }
            break (code, expired, cancelled());
        }
        logs.update();
        if live { logs.publish(dir, tree.pid())?; }
        if logs.failed() { return Err(io::Error::other("child log capture failed")); }
        if cancelled() { break (1, false, true); }
        if Instant::now() >= deadline { break (1, true, false); }
        if let Some(control) = lifecycle {
            control.observe(tree, dir, capture, deadline, parent)?;
        }
        thread::sleep(deadline.saturating_duration_since(Instant::now()).min(Duration::from_millis(15)));
    };
    let grace = Instant::now() + Duration::from_secs(5);
    loop {
        let census = tree.census()?;
        let interrupted = interrupted || cancelled();
        logs.update();
        let held = logs.held();
        if interrupted || timed_out || logs.failed() || (census.remaining.is_empty() && !held) || Instant::now() >= grace {
            return Ok(Terminal { code, timed_out, cancelled: interrupted, census, held });
        }
        thread::sleep(Duration::from_millis(40));
    }
}

fn observation_failure_record(
    pid: u32,
    first: &io::Error,
    stopped: &io::Result<Option<usize>>,
    drained: bool,
    cleanup_failed: bool,
    capture_status: &str,
) -> String {
    let os_error = first.raw_os_error().unwrap_or(0);
    let stop_succeeded = stopped.is_ok();
    let mut body = format!(
        r#"{{"schema":1,"pid":{pid},"cleanup_failed":{cleanup_failed},"os_error":{os_error},"capture_status":{capture_status},"stop_succeeded":{stop_succeeded},"drained":{drained}"#,
    );
    #[cfg(target_os = "windows")]
    if let Ok(Some(started)) = stopped {
        // The Windows stop returns this total only after observing zero active job members.
        body.push_str(&format!(r#","post_stop_job_empty":true,"post_stop_started":{started}"#));
    }
    body.push('}');
    body
}

fn supervise(args: &[String]) -> io::Result<bool> {
    if args.len() < 7 { return Err(io::Error::other("incomplete launch request")); }
    let dir = PathBuf::from(&args[0]);
    let cwd = Path::new(&args[1]);
    let timeout = args[2].parse::<u64>().ok().filter(|ms| (1..=86_400_000).contains(ms));
    let parent = args[3].parse::<u32>().ok().filter(|pid| *pid > 0);
    let (Some(timeout), Some(parent)) = (timeout, parent) else {
        return Err(io::Error::other("invalid supervision limits"));
    };
    if !dir.is_absolute() || !cwd.is_absolute() || !cwd.is_dir() || !dir.is_dir() {
        return Err(io::Error::other("missing absolute launch directory"));
    }
    let capture = &args[4];
    if capture.len() != 32 || !capture.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(io::Error::other("invalid capture identity"));
    }
    let tree_control = args[5] == "control";
    let mut lifecycle = Lifecycle::for_client(&args[5], &dir, &args[6..])?;
    #[cfg(target_os = "windows")]
    let selected = steady_initial::selected(&args[5], &dir, &args[6..])?;
    #[cfg(not(target_os = "windows"))]
    let selected: Option<()> = None;
    let live = args[5] == "live" || lifecycle.is_some() || selected.is_some();
    let argv = if tree_control {
        if args.len() != 7 || !matches!(args[6].as_str(), "leftover-process" | "leftover-grandchild" | "extra-process") {
            return Err(io::Error::other("unknown startup control"));
        }
        vec![env::current_exe()?.to_string_lossy().into_owned(), "control".to_owned(), args[6].clone(), args[0].clone()]
    } else {
        if (!live && args[5] != "run") || !Path::new(&args[6]).is_absolute() {
            return Err(io::Error::other("missing absolute executable"));
        }
        args[6..].to_vec()
    };
    let start = Instant::now();
    let deadline = start + Duration::from_millis(timeout);
    record(&dir, "started.json", r#"{"schema":1,"result":"incomplete"}"#)?;
    if cancelled(&dir, parent) {
        record(&dir, "no-child.json",
            r#"{"schema":1,"spawned":false,"cancelled":true,"cleanup_failed":false}"#)?;
        return Ok(false);
    }
    if Instant::now() >= deadline {
        return Err(io::Error::other("expired before native start"));
    }
    let (mut logs, writers) = match Streams::open(&dir, start, capture, live) {
        Ok(pair) => pair,
        Err((error, drained)) => {
            let _ = record(&dir, "start-failed.json", &format!(
                r#"{{"schema":1,"kind":"stream-setup","drained":{drained},"os_error":{}}}"#, error.raw_os_error().unwrap_or(0)));
            return Err(error);
        }
    };
    // Pipe readers share this origin and may see output before Tree::start returns.
    let begin = live.then(|| start.elapsed());
    #[cfg(target_os = "windows")]
    let launched = if let Some(nomination)=selected {
        platform::Tree::start_steady(&argv,cwd,&dir,deadline,writers,parent,nomination,capture)
    } else {platform::Tree::start(&argv,cwd,&dir,deadline,tree_control,writers,parent)};
    #[cfg(not(target_os = "windows"))]
    let launched = platform::Tree::start(&argv, cwd, &dir, deadline, tree_control, writers, parent);
    if let Some(begin) = begin {
        logs.record_native_start(begin, start.elapsed());
    }
    let mut tree = match launched {
        Ok(tree) => tree,
        Err(error) => {
            let drained = logs.drain();
            let kind = match error.kind() {
                io::ErrorKind::PermissionDenied => "access-denied",
                io::ErrorKind::NotFound => "image-unavailable",
                _ => "native-os-error",
            };
            let status = if live {
                format!(r#","capture_status":{}"#, logs.snapshot(None, true))
            } else {
                String::new()
            };
            let _ = record(&dir, "start-failed.json", &format!(
                r#"{{"schema":1,"kind":"{kind}","drained":{drained},"os_error":{}{status}}}"#, error.raw_os_error().unwrap_or(0)));
            return Err(error);
        }
    };
    let process = tree.pid();
    let result = (|| {
        logs.update();
        if live { logs.publish(&dir, process)?; }
        record(&dir, "running.json", &format!(
            r#"{{"schema":1,"capture":"{capture}","pid":{process}}}"#))?;
        observe(&mut tree, &dir, deadline, parent, &mut logs, live, capture, &mut lifecycle)
    })();
    let stopped = tree.stop();
    drop(tree);
    let drained = logs.drain();
    let mut cleanup_failed = stopped.is_err() || !drained;
    let observation = logs.snapshot(Some(process), true);
    let mut terminal = match result {
        Ok(terminal) => terminal,
        Err(first) => {
            let failure = observation_failure_record(process, &first, &stopped, drained, cleanup_failed, &observation);
            let _ = record(&dir, "observation-failed.json", &failure);
            return Err(first);
        }
    };
    // Keep the observed pre-cleanup remainder even if the final job is empty.
    let post_stop_job_empty = match stopped {
        Ok(Some(total)) if total >= terminal.census.started => {
            terminal.census.started = total;
            // Windows Tree::stop returns Some only after accounting reports zero active members.
            cfg!(target_os = "windows")
        }
        Ok(None) => false,
        _ => {
            cleanup_failed = true;
            terminal.census.complete = false;
            false
        }
    };
    terminal.census.remaining.sort();
    let names = terminal.census.remaining.iter().map(|s| string(s)).collect::<Vec<_>>().join(",");
    terminal.cancelled |= cancelled(&dir, parent);
    let passed = terminal.code == 0 && !terminal.timed_out && !terminal.cancelled && !cleanup_failed;
    let mut witness = String::new();
    if let Some(control) = lifecycle {
        if !terminal.timed_out && !terminal.cancelled && !cleanup_failed && !terminal.held
            && terminal.census.complete && terminal.census.remaining.is_empty()
        {
            witness = control.confirmed_exit(terminal.code);
        }
    }
    let post_stop = if post_stop_job_empty { r#","post_stop_job_empty":true"# } else { "" };
    let body = format!(
        concat!(r#"{{"schema":1,"pid":{},"code":{},"started":{},"accounting_complete":{},"remaining":[{}],"held":{},"#,
                r#""timed_out":{},"cancelled":{},"cleanup_failed":{},"elapsed_ms":{},"capture_status":{}{}{}}}"#),
        process, terminal.code, terminal.census.started, terminal.census.complete, names, terminal.held,
        terminal.timed_out, terminal.cancelled, cleanup_failed, start.elapsed().as_millis(), observation, post_stop, witness);
    record(&dir, "terminal.json", &body)?;
    Ok(passed)
}

// The pin writer accepts only a prepared local document and a fresh fixed
// destination beside the verified stage. It never replaces an older pin file.
fn publish_pins(input: &str, run: &str, expected: &str) -> io::Result<bool> {
    let source = Path::new(input);
    let folder = Path::new(run);
    let root = env::current_dir()?;
    let base = root.join(".data/testing/experiences/movement/multiplayer");
    if !source.starts_with(root.join(".data/validation/launch"))
        || source.file_name().is_none_or(|name| name != "pending-pins.json")
        || folder.parent() != Some(base.as_path()) || !folder.join("stage/stage.json").is_file()
    {
        return Err(io::Error::other("invalid reviewed pin publication"));
    }
    let bytes = std::fs::read_to_string(source)?;
    verify_pending_pins(&bytes, expected)?;
    record_with(folder, "live.pins.json", |output| {
        output.write_all(bytes.as_bytes())
    })?;
    Ok(true)
}

fn verify_pending_pins(bytes: &str, expected: &str) -> io::Result<()> {
    use sha2::{Digest, Sha256};
    use std::fmt::Write as _;

    if expected.len() != 64 || !expected.bytes().all(|b| matches!(b, b'0'..=b'9' | b'A'..=b'F')) {
        return Err(io::Error::other("invalid expected pin digest"));
    }
    let mut actual = String::with_capacity(64);
    for byte in Sha256::digest(bytes.as_bytes()).iter() {
        write!(actual, "{byte:02X}").expect("writing to a String cannot fail");
    }
    if actual != expected {
        return Err(io::Error::other("pending pin digest differs"));
    }
    let body = bytes.strip_suffix('\n').ok_or_else(|| io::Error::other("missing pin terminator"))?;
    if !body.starts_with("{\"SourceInputs\":[") || !body.ends_with('}') {
        return Err(io::Error::other("invalid prepared pin document"));
    }
    Ok(())
}

fn role_sha256(path: &Path) -> io::Result<()> {
    use sha2::{Digest, Sha256};
    use std::fmt::Write as _;
    use std::io::Read;

    let basename = path.file_name().and_then(|name| name.to_str())
        .and_then(|name| name.strip_suffix(env::consts::EXE_SUFFIX));
    if !path.is_absolute()
        || !matches!(basename, Some("wreckshop" | "wreckshop-worker" | "wreckshop-client-incompatible"))
    {
        return Err(io::Error::other("expected an absolute role binary path"));
    }
    if !path.symlink_metadata()?.is_file() {
        return Err(io::Error::other("expected an ordinary role binary"));
    }
    for parent in path.ancestors().skip(1) {
        if !parent.symlink_metadata()?.is_dir() {
            return Err(io::Error::other("expected an ordinary role directory"));
        }
    }

    let mut file = File::open(path)?;
    let mut digest = Sha256::new();
    let mut buffer = [0; 64 * 1024];
    loop {
        match file.read(&mut buffer) {
            Ok(0) => break,
            Ok(len) => digest.update(&buffer[..len]),
            Err(error) if error.kind() == io::ErrorKind::Interrupted => continue,
            Err(error) => return Err(error),
        }
    }

    let mut hex = String::with_capacity(64);
    for byte in digest.finalize().iter() {
        write!(&mut hex, "{byte:02X}").expect("writing to a String cannot fail");
    }
    let mut stdout = io::stdout().lock();
    writeln!(stdout, "{hex}")?;
    stdout.flush()
}

fn dispatch() -> io::Result<bool> {
    let mut raw = env::args_os().skip(1);
    if raw.next().as_deref() == Some(std::ffi::OsStr::new("role-sha256")) {
        return match (raw.next(), raw.next()) {
            (Some(path), None) => role_sha256(Path::new(&path)).map(|()| true),
            _ => Err(io::Error::other("expected one role binary argument")),
        };
    }
    let args = env::args().skip(1).collect::<Vec<_>>();
    match args.first().map(String::as_str) {
        Some("control") if args.len() == 3 => control(&args[1], Path::new(&args[2])).map(|()| true),
        #[cfg(target_os = "windows")]
        Some("contact-clock") if args.len() == 3 =>
            contact_clock::observe(Path::new(&args[1]), &args[2]).map(|()| true),
        #[cfg(target_os = "windows")]
        Some("hold") if args.len() == 3 => {
            let parent = args[1].parse::<u32>().ok().filter(|pid| *pid > 0);
            let life = args[2].parse::<u64>().ok().filter(|ms| (1..=600_000).contains(ms));
            let (Some(parent), Some(life)) = (parent, life) else {
                return Err(io::Error::other("invalid hold limits"));
            };
            hold::run(parent, Duration::from_millis(life))
        }
        Some("supervise") => supervise(&args[1..]),
        Some("publish-pins") if args.len() == 4 => publish_pins(&args[1], &args[2], &args[3]),
        _ => Err(io::Error::other("unknown launch operation")),
    }
}

fn main() -> ExitCode {
    match dispatch() {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::from(1),
        Err(error) => {
            // Never serialize argv, addresses, environment or hook exceptions.
            eprintln!("launch observation unavailable ({:?})", error.kind());
            ExitCode::from(2)
        }
    }
}
