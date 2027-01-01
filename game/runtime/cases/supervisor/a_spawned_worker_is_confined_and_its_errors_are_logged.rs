#[test]
fn a_spawned_worker_is_confined_and_its_errors_are_logged() {
    if std::env::var_os(HELD_CHILD).is_some() {
        // This process plays the Host, so the case can read its standard error.
        // Its worker is this harness, which refuses `--live` and exits. An exit
        // before the job is assigned leaves no job, so try a few times.
        let confined = (0..20).any(|_| {
            let Ok(mut worker) = Worker::spawn(&held_config(), HELD_ENVELOPE.incarnation, None)
            else {
                panic!("the worker did not start");
            };
            worker.child.wait().unwrap();
            #[cfg(windows)]
            let confined = worker._confinement.is_some();
            #[cfg(not(windows))]
            let confined = true;
            confined
        });
        std::process::exit(if confined { 0 } else { 1 });
    }

    let host = held_command("a_spawned_worker_is_confined_and_its_errors_are_logged")
        .stderr(Stdio::piped())
        .output()
        .unwrap();
    let errors = String::from_utf8_lossy(&host.stderr);
    assert!(host.status.success(), "no worker was confined: {errors}");
    let prefix = format!("worker_stderr incarnation={} pid=", HELD_ENVELOPE.incarnation);
    assert!(
        errors
            .lines()
            .any(|line| line.starts_with(&prefix) && line.contains("live")),
        "{errors}"
    );
}
