// Shared handshake for the native-world observer. The selected host module
// owns process isolation and inspection. No shell or additional crates.
use std::{env, fs, io, path::Path, process::{Child, Command, Stdio},
          thread, time::{Duration, Instant}};

struct Owned {
    child: Child,
    _guard: host::Guard,
}

impl Owned {
    fn stop(&mut self) -> io::Result<()> {
        if self.child.try_wait()?.is_some() {
            return Err(io::Error::other("probe exited before timeout cleanup"));
        }
        let group = host::stop(&mut self.child);
        if let Err(reason) = &group {
            // Still reap our own child when group cleanup fails. The group
            // failure remains fatal even if the direct fallback succeeds.
            self.child.kill().map_err(|direct| io::Error::other(
                format!("group stop failed {reason}, direct stop failed {direct}")
            ))?;
        }
        let deadline = Instant::now() + Duration::from_secs(5);
        loop {
            if let Some(status) = self.child.try_wait()? {
                if status.success() { return Err(io::Error::other("unexpected natural exit")); }
                return group;
            }
            if Instant::now() >= deadline { return Err(io::Error::other("probe did not stop")); }
            thread::sleep(Duration::from_millis(5));
        }
    }
}

impl Drop for Owned {
    fn drop(&mut self) {
        if !matches!(self.child.try_wait(), Ok(Some(_))) {
            if let Err(error) = self.stop() {
                eprintln!("world probe cleanup failed: {error}");
            }
        }
    }
}

fn main() -> io::Result<()> {
    let args: Vec<_> = env::args_os().skip(1).collect();
    let [exe, dir, cancel, watch, workers, order, extra @ ..] = args.as_slice() else {
        return Err(io::Error::other("invalid supervisor request"));
    };
    let hang = extra.len() == 1 && extra[0] == "--hang";
    let inspect = watch == "inspect";
    let out = Path::new(dir).join("stdout.log");
    let err = Path::new(dir).join("stderr.log");
    let cancelled = || -> io::Result<()> {
        if Path::new(cancel).try_exists()? || Path::new(dir).join("cancel").try_exists()? {
            return Err(io::Error::other("cancelled"));
        }
        Ok(())
    };
    let mut command = Command::new(exe);
    command.arg(workers).arg(order).args(extra).stdin(Stdio::piped())
        .stdout(fs::File::create_new(&out)?).stderr(fs::File::create_new(&err)?);
    host::configure(&mut command, inspect);
    cancelled()?;
    let guard = host::guard()?;
    let child = command.spawn()?;
    let start = Instant::now();
    let mut owned = Owned { child, _guard: guard };
    println!("pid {}", owned.child.id());
    let timeout = Duration::from_secs(if hang { 5 } else { 30 });
    loop {
        cancelled()?;
        if let Some(status) = owned.child.try_wait()? {
            return Err(io::Error::other(format!("probe exited before ready {status}")));
        }
        if fs::metadata(&out)?.len() > 1024 * 1024 {
            return Err(io::Error::other("unexpected probe output size"));
        }
        let report = fs::read_to_string(&out)?;
        if report.ends_with('\n') && report.lines().last() == Some("ready") {
            if hang || start.elapsed() >= timeout { return Err(io::Error::other("unexpected ready")); }
            break;
        }
        if start.elapsed() >= timeout {
            owned.stop()?;
            if !hang { return Err(io::Error::other("ready timeout")); }
            println!("timeout stopped");
            return Ok(());
        }
        thread::sleep(Duration::from_millis(5));
    }
    if inspect { host::observe(&owned.child, &owned._guard, &err)?; }
    cancelled()?;
    if owned.child.try_wait()?.is_some() { return Err(io::Error::other("early probe exit")); }
    drop(owned.child.stdin.take().ok_or_else(|| io::Error::other("missing stdin"))?);
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        cancelled()?;
        if let Some(status) = owned.child.try_wait()? {
            if !status.success() { return Err(io::Error::other(format!("probe exited {status}"))); }
            println!("ready stopped");
            return Ok(());
        }
        if Instant::now() >= deadline { return Err(io::Error::other("shutdown timeout")); }
        thread::sleep(Duration::from_millis(5));
    }
}
