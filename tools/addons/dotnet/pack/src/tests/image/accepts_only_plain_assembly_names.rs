#[test]
fn accepts_only_plain_assembly_names() {
    assert!(is_file_name("System.Runtime.dll"));
    for name in [".dll", "../a.dll", "a\\b.dll", "a.exe", "é.dll"] {
        assert!(!is_file_name(name), "{name}");
    }
}
