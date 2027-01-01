#[test]
fn a_linked_export_is_refused() {
    use super::read_module;
    use std::{fs, path::Path, process};

    // A junction needs no extra rights, unlike a symbolic link.
    fn junction(target: &Path, link: &Path) {
        let output = process::Command::new("cmd")
            .args(["/C", "mklink", "/J"])
            .args([link, target])
            .output()
            .unwrap();
        assert!(output.status.success(), "{output:?}");
    }

    let base = std::env::temp_dir().join(format!("selection-link-{}", process::id()));
    let root = base.join("project");
    let folder = root.join("exports").join("addon");
    let module = folder.join("addon.wasm");
    fs::create_dir_all(&folder).unwrap();
    fs::write(&module, b"\0asm").unwrap();
    assert_eq!(read_module(&root, &module).unwrap(), b"\0asm");

    // Only the link differs: its target is the same export, moved outside.
    let outside = base.join("outside");
    fs::rename(&folder, &outside).unwrap();
    junction(&outside, &folder);
    assert_eq!(fs::read(&module).unwrap(), b"\0asm");
    let error = read_module(&root, &module).unwrap_err();
    assert!(error.ends_with("addon is a link"), "{error}");

    // The path up to the project root may contain links.
    fs::remove_dir(&folder).unwrap();
    fs::rename(&outside, &folder).unwrap();
    let linked = base.join("linked");
    junction(&root, &linked);
    let through = linked.join("exports").join("addon").join("addon.wasm");
    assert_eq!(read_module(&linked, &through).unwrap(), b"\0asm");

    fs::remove_file(&module).unwrap();
    fs::create_dir(&module).unwrap();
    let error = read_module(&root, &module).unwrap_err();
    assert!(error.ends_with("is not a file"), "{error}");

    // Removes the junction itself, never its target.
    fs::remove_dir(&linked).unwrap();
    fs::remove_dir_all(&base).unwrap();
}
