#[test]
fn native_file_roundtrip_closes_cleanly() -> io::Result<()> {
    run("native_file_roundtrip_closes_cleanly", Case::Roundtrip)
}
