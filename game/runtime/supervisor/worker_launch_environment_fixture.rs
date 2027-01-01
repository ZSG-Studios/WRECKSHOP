const LAUNCH_ENV_HOST: &str = "WRECKSHOP_TEST_L198_HOST";
const LAUNCH_ENV_PROBE: &str = "WRECKSHOP_TEST_L198_PROBE";
const LAUNCH_ENV_SENTINEL: &str = "WRECKSHOP_TEST_L198_SENTINEL";
const LAUNCH_ENV_VALUE: &str = "ws310-synthetic-sentinel";
const LAUNCH_ENV_SELECTION: &str = "ws310-synthetic-selection";
const LAUNCH_ENV_MIXED: &str = "Wreckshop_Protocol_Deadline_Selection";
const LAUNCH_ENV_PROBE_OBSERVED: i32 = 41;
const LAUNCH_ENV_HOST_OBSERVED: i32 = 42;

fn check_worker_launch_environment(test: &str, selector: Option<&str>) {
    let probe = std::env::var_os(LAUNCH_ENV_PROBE)
        .map(PathBuf::from)
        .expect("missing pinned L198 probe executable");
    assert!(probe.is_absolute() && probe.is_file(), "invalid L198 probe path");

    if std::env::var_os(LAUNCH_ENV_HOST).as_deref() == Some(std::ffi::OsStr::new(test)) {
        check_environment_from_supervised_children(probe, selector);
        // Normal libtest success (including zero matches) cannot pass the outer leaf.
        std::process::exit(LAUNCH_ENV_HOST_OBSERVED);
    }

    let (_, module) = module_path!().split_once("::").expect("libtest module");
    let mut host = Command::new(std::env::current_exe().expect("test harness path"));
    host.arg("--exact")
        .arg(format!("{module}::{test}"))
        .arg("--nocapture")
        .env_clear()
        .env(LAUNCH_ENV_HOST, test)
        .env(LAUNCH_ENV_PROBE, probe)
        .env(LAUNCH_ENV_SENTINEL, LAUNCH_ENV_VALUE)
        .stdout(Stdio::null())
        .stdin(Stdio::null());
    if let Some(key) = selector {
        host.env(key, LAUNCH_ENV_SELECTION);
    }
    host.env(WORKER_LOG_ENV, "ws310-inert-log-sentinel");
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        host.creation_flags(job::DETACHED_PROCESS);
    }

    let mut child = host.spawn().expect("start isolated L198 host");
    match poll_launch_host_exit(&mut child, Duration::from_secs(20)) {
        Ok(status) => assert_eq!(status.code(), Some(LAUNCH_ENV_HOST_OBSERVED)),
        Err(observation) => {
            // Kill only the process owned by this leaf. try_wait reaps an exit on Unix.
            let stop = child.kill();
            let exit = poll_launch_host_exit(&mut child, Duration::from_secs(2));
            panic!(
                "isolated L209 host failed: {observation}; owned stop: {stop:?}; exit/reap: {exit:?}"
            );
        }
    }
}

fn poll_launch_host_exit(
    child: &mut Child,
    budget: Duration,
) -> Result<std::process::ExitStatus, String> {
    let until = Instant::now() + budget;
    loop {
        let remaining = until.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            return Err("exit/reap deadline elapsed".to_owned());
        }
        match child.try_wait() {
            Ok(Some(status)) => return Ok(status),
            Ok(None) => thread::sleep(POLL_INTERVAL.min(remaining)),
            Err(error) => return Err(format!("exit/reap query failed: {error}")),
        }
    }
}

fn check_environment_from_supervised_children(probe: PathBuf, selector: Option<&str>) {
    let expected = Some(std::ffi::OsStr::new(LAUNCH_ENV_SELECTION));
    let canonical = selector
        .filter(|key| cfg!(windows) || *key == HOST_DEADLINE_SELECTION_ENV)
        .and(expected);
    let mixed = selector
        .filter(|key| cfg!(windows) || *key == LAUNCH_ENV_MIXED)
        .and(expected);

    let check_host = || {
        assert!(std::env::var_os(HOST_DEADLINE_SELECTION_ENV).as_deref() == canonical);
        assert!(std::env::var_os(LAUNCH_ENV_MIXED).as_deref() == mixed);
        assert!(
            std::env::var_os(LAUNCH_ENV_SENTINEL).as_deref()
                == Some(std::ffi::OsStr::new(LAUNCH_ENV_VALUE))
        );
        assert!(
            std::env::var_os(WORKER_LOG_ENV).as_deref()
                == Some(std::ffi::OsStr::new("ws310-inert-log-sentinel"))
        );
    };
    check_host();

    let mut config = held_config();
    config.worker = probe;
    config.startup_timeout = Duration::from_secs(4);
    let mut supervisor = Supervisor::start(config).expect("start L198 supervisor");
    let result = observe_two_worker_launches(&mut supervisor);
    supervisor.request_shutdown();
    let until = Instant::now() + Duration::from_secs(5);
    while supervisor.shutdown_complete().is_none() && Instant::now() < until {
        thread::sleep(POLL_INTERVAL);
    }
    let shutdown = supervisor.shutdown_complete();
    match (result, shutdown) {
        (Ok(()), Some(true)) => {}
        (observation, cleanup) => {
            let disposition = match cleanup {
                Some(true) => "clean shutdown",
                Some(false) => "finished with unclean shutdown",
                None => "shutdown observation deadline elapsed",
            };
            panic!("L209 worker observations: {observation:?}; cleanup: {disposition}");
        }
    }
    assert_eq!(supervisor.dropped_telemetry(), 0);
    check_host();
}

fn observe_two_worker_launches(supervisor: &mut Supervisor) -> Result<(), String> {
    let until = Instant::now() + Duration::from_secs(10);
    let mut expected_incarnation = FIRST_INCARNATION;
    while Instant::now() < until {
        match supervisor.poll_telemetry() {
            Some(Telemetry::Lost {
                incarnation,
                pid: Some(pid),
                reason: Failure::Exited(Some(LAUNCH_ENV_PROBE_OBSERVED)),
            }) if incarnation == expected_incarnation && pid != 0 => {
                if incarnation == FIRST_INCARNATION + 1 {
                    return Ok(());
                }
                expected_incarnation += 1;
            }
            Some(other) => return Err(format!("unexpected L198 telemetry: {other:?}")),
            None => thread::sleep(POLL_INTERVAL),
        }
    }
    Err(format!("L198 observation timed out at incarnation {expected_incarnation}"))
}
