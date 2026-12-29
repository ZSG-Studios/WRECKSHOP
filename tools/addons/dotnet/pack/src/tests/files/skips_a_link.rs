/// Unix links to a file, which a check that follows links would list.
/// Windows uses a junction, since a file link needs a system setting.
#[test]
fn skips_a_link() {
    let folder = Folder::new("link");
    let target = Folder::new("target");
    folder.write("a.dll");
    target.write("c.dll");
    let to = if cfg!(windows) {
        target.0.clone()
    } else {
        target.0.join("c.dll")
    };
    link(&to, &folder.0.join("b.dll"));
    assert_eq!(assemblies(&folder.0, 2).unwrap(), ["a.dll"]);
}
