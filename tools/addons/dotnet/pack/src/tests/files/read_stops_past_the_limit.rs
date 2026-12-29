#[test]
fn read_stops_past_the_limit() {
    let folder = Folder::new("read");
    folder.write("a.dll");
    let file = folder.0.join("a.dll");
    assert_eq!(read(&file, 5).unwrap(), b"MZ123");
    let error = read(&file, 4).unwrap_err();
    assert!(error.contains("exceeds 4 bytes"), "{error}");
}
