#[test]
fn a_failed_check_ends_the_worker_with_an_error() {
    struct Fixture(std::path::PathBuf);
    impl Drop for Fixture {
        fn drop(&mut self) {
            let _ = std::fs::remove_file(&self.0);
        }
    }

    let scratch = std::path::Path::new(env!("CARGO_TARGET_TMPDIR"));
    std::fs::create_dir_all(scratch).unwrap();
    for (case, bytes, reason) in [
        (
            "declining",
            wat::parse_str(DECLINING).unwrap(),
            "V1: valid request declined",
        ),
        ("invalid", b"not wasm".to_vec(), "magic header not detected"),
    ] {
        let path = scratch.join(format!("wreck-cli-{case}-{}.wasm", std::process::id()));
        let mut file = std::fs::File::options()
            .write(true)
            .create_new(true)
            .open(&path)
            .unwrap();
        let fixture = Fixture(path);
        let written = std::io::Write::write_all(&mut file, &bytes);
        drop(file);
        written.unwrap();
        let output = Command::new(WORKER)
            .args(["--check-addon", "direct"])
            .arg(&fixture.0)
            .output()
            .unwrap();
        let errors = String::from_utf8_lossy(&output.stderr);
        assert!(!output.status.success(), "{reason}");
        assert!(errors.contains(reason), "{errors}");
        assert!(
            output.stdout.is_empty(),
            "unexpected discovery stdout: {}",
            String::from_utf8_lossy(&output.stdout)
        );
    }

    // Control: the program can exit with success. No input is an empty module.
    let empty = b"\0asm\x01\0\0\0";
    let mut worker = Command::new(WORKER).stdin(Stdio::piped()).spawn().unwrap();
    std::io::Write::write_all(&mut worker.stdin.take().unwrap(), empty).unwrap();
    assert!(worker.wait().unwrap().success());
}
