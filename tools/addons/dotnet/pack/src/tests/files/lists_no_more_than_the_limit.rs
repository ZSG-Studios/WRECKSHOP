#[test]
fn lists_no_more_than_the_limit() {
    let folder = Folder::new("list");
    for name in ["b.dll", "a.DLL", "c.txt"] {
        folder.write(name);
    }
    assert_eq!(assemblies(&folder.0, 2).unwrap(), ["a.DLL", "b.dll"]);
    let error = assemblies(&folder.0, 1).unwrap_err();
    assert!(error.contains("more than 1 assemblies"), "{error}");
}
