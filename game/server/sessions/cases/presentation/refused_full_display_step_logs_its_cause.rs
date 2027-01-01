#[test]
fn refused_full_display_step_logs_its_cause() {
    const CHILD: &str = "WRECKSHOP_REFUSED_DISPLAY_CHILD";
    const NAME: &str =
        "server::sessions::presentation::tests::refused_full_display_step_logs_its_cause";
    if std::env::var_os(CHILD).is_some() {
        check_full_display_catch_up(FullDisplayCatchUp::MissingCheckpoint);
        return;
    }
    // The line goes to the error stream, so a child runs the refusal and this reads it.
    let mut command = std::process::Command::new(std::env::current_exe().unwrap());
    command
        .args([NAME, "--exact", "--nocapture", "--test-threads=1"])
        .env(CHILD, "1");
    #[cfg(windows)]
    std::os::windows::process::CommandExt::creation_flags(&mut command, 0x0800_0000); // CREATE_NO_WINDOW
    let output = command.output().unwrap();
    let errors = String::from_utf8_lossy(&output.stderr);
    assert!(output.status.success(), "{errors}");
    let lines: Vec<_> = errors
        .lines()
        .filter(|line| line.starts_with("full display scheduling failed"))
        .collect();
    assert_eq!(
        lines,
        ["full display scheduling failed: Full display trigger or prior checkpoint has no committed lane record"]
    );
}
