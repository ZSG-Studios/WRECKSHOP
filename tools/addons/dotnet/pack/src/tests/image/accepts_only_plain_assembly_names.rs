#[test]
fn accepts_only_plain_assembly_names() {
    assert!(is_file_name("System.Runtime.dll"));
    for name in [".dll", "../a.dll", "a\\b.dll", "a.exe", "é.dll"] {
        assert!(!is_file_name(name), "{name}");
    }

    let passive = "System.Runtime.dll\n".repeat(FRAMEWORK_COUNT);
    let correct = format!("{passive}System.Private.CoreLib.dll\n");
    let names = passive_names(&correct).unwrap();
    assert_eq!(names, vec!["System.Runtime.dll"; FRAMEWORK_COUNT]);
    let wrong = format!("{passive}System.Other.dll\n");
    assert_eq!(
        passive_names(&wrong).unwrap_err(),
        "the framework list must end with System.Private.CoreLib.dll"
    );
}
