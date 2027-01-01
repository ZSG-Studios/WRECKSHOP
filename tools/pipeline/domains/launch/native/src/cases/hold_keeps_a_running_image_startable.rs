#[test]
fn hold_keeps_a_running_image_startable() {
    // The test harness is itself a running image, as a Host role is.
    let image = std::env::current_exe().unwrap();
    let mut held = Held::default();
    held.add("file", &image).unwrap();
    let status = std::process::Command::new(&image)
        .args(["--exact", "no-such-test"])
        .stdout(std::process::Stdio::null())
        .status()
        .unwrap();
    assert!(status.success());
}
