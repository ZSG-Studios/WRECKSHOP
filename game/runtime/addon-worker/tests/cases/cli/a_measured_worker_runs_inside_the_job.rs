#[test]
fn a_measured_worker_runs_inside_the_job() {
    // The child compiles this module in the job. The guest then declines its
    // first request, so the child fails only after it has used memory there.
    let module = std::path::Path::new(env!("CARGO_TARGET_TMPDIR"))
        .join(format!("wreck-measure-{}.wasm", std::process::id()));
    std::fs::write(&module, wat::parse_str(DECLINING).unwrap()).unwrap();
    let output = Command::new(WORKER)
        .args(["--measure-addon", "direct"])
        .arg(&module)
        .output();
    std::fs::remove_file(&module).unwrap();
    let output = output.unwrap();
    let errors = String::from_utf8_lossy(&output.stderr);
    assert!(!output.status.success());
    if !cfg!(windows) {
        assert!(errors.contains("needs a Windows job"), "{errors}");
        return;
    }
    assert!(errors.contains("the measured worker failed: "), "{errors}");
    // Only the child runs the guest, and only after the byte that is sent once
    // the job holds it.
    assert!(errors.contains("V1: valid request declined"), "{errors}");
    // The job keeps count of a child that has exited.
    let printed = String::from_utf8_lossy(&output.stdout);
    let fields: Vec<_> = printed.trim_end().split(' ').collect();
    let [memory, peak, cap, processes] = fields[..] else {
        panic!("{printed}");
    };
    assert_eq!(memory, "MEMORY", "{printed}");
    assert_eq!(cap, "cap_bytes=536870912", "{printed}");
    assert_eq!(processes, "job_processes=1", "{printed}");
    let peak = peak
        .strip_prefix("peak_commit_bytes=")
        .and_then(|bytes| bytes.parse::<u64>().ok());
    assert!(
        peak.is_some_and(|peak| (1..512 * 1024 * 1024).contains(&peak)),
        "{printed}"
    );
}
