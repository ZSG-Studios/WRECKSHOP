#[test]
fn hold_releases_when_its_launcher_is_gone() {
    use std::cell::{Cell, RefCell};
    use std::io::BufRead;
    use std::process::{Command, Stdio};

    // A second copy of this harness is the launcher. It lives until it is killed
    // or its input closes. It never reports success, so a run that inherits the
    // variable fails instead of passing without a check.
    if std::env::var_os("WRECKSHOP_HOLD_LAUNCHER").is_some() {
        let _ = io::stdin().lock().read_line(&mut String::new());
        std::process::exit(3);
    }
    let folder = Folder::new("gone");
    let input = folder.0.join("input");
    fs::write(&input, "original").unwrap();
    let hold = format!("file {}", input.display());

    // Closed pipe, dead launcher and expired limit each release the input.
    let (send, lines) = mpsc::channel::<io::Result<String>>();
    send.send(Ok(hold.clone())).unwrap();
    send.send(Ok("check 7".to_owned())).unwrap();
    drop(send);
    let mut output = Vec::new();
    assert!(serve(lines, &mut output, || true, Duration::from_secs(5)).unwrap());
    assert_eq!(output, b"same 7 1\n");
    fs::write(&input, "closed pipe").unwrap();

    let (send, lines) = mpsc::channel::<io::Result<String>>();
    send.send(Ok(hold.clone())).unwrap();
    assert!(!serve(lines, &mut Vec::new(), || true, Duration::from_millis(1)).unwrap());
    fs::write(&input, "expired").unwrap();

    // A real launcher, judged by the production liveness check. No other test in
    // this harness asks about a launcher: the check keeps the first one it sees.
    let child = Command::new(std::env::current_exe().unwrap())
        .args(["--exact", "hold_custody::hold_releases_when_its_launcher_is_gone"])
        .env("WRECKSHOP_HOLD_LAUNCHER", "1")
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .spawn()
        .unwrap();
    let pid = child.id();
    let child = RefCell::new(child);
    let asked = Cell::new(0);
    let alive = || {
        // Two answers come first, for the hold line and the check line.
        asked.set(asked.get() + 1);
        if asked.get() == 3 {
            assert!(OpenOptions::new().append(true).open(&input).is_err(), "input writable while held");
            let mut child = child.borrow_mut();
            child.kill().unwrap();
            child.wait().unwrap();
        }
        crate::platform::parent_running(pid)
    };
    let (send, lines) = mpsc::channel::<io::Result<String>>();
    send.send(Ok(hold.clone())).unwrap();
    send.send(Ok("check 8".to_owned())).unwrap();
    let mut output = Vec::new();
    assert!(!serve(lines, &mut output, alive, Duration::from_secs(5)).unwrap());
    assert_eq!(asked.get(), 3);
    assert_eq!(output, b"same 8 1\n");
    fs::write(&input, "dead launcher").unwrap();
    drop(send);
}
