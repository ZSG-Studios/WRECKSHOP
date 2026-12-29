#[test]
fn a_failed_check_ends_the_worker_with_an_error() {
    let file = std::env::temp_dir().join(format!("wreck-cli-{}.wasm", std::process::id()));
    for (bytes, reason) in [
        (
            wat::parse_str(DECLINING).unwrap(),
            "V1: valid request declined",
        ),
        (b"not wasm".to_vec(), "magic header not detected"),
    ] {
        std::fs::write(&file, bytes).unwrap();
        let output = Command::new(WORKER)
            .args(["--check-addon", "direct"])
            .arg(&file)
            .output()
            .unwrap();
        let errors = String::from_utf8_lossy(&output.stderr);
        assert!(!output.status.success(), "{reason}");
        assert!(errors.contains(reason), "{errors}");
    }
    std::fs::remove_file(&file).unwrap();

    // Control: the program can exit with success. No input is an empty module.
    let empty = b"\0asm\x01\0\0\0";
    let mut worker = Command::new(WORKER).stdin(Stdio::piped()).spawn().unwrap();
    std::io::Write::write_all(&mut worker.stdin.take().unwrap(), empty).unwrap();
    assert!(worker.wait().unwrap().success());
}
