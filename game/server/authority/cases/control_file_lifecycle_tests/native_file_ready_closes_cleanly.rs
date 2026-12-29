#[test]
fn native_file_ready_closes_cleanly() -> io::Result<()> {
    run("native_file_ready_closes_cleanly", Case::Clean)
}
