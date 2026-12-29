#[test]
fn unreadable_entries_are_refused_by_name() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    refuse(
        "not-utf8",
        "blank",
        &format!("{MANIFEST} is not UTF-8"),
        |p| {
            // Inside a comment, so a lossy decode would accept the file.
            let mut bytes = fs::read(p.path(MANIFEST)).unwrap();
            bytes.extend(b"# \xff\n");
            p.write(MANIFEST, bytes);
        },
    );
    refuse(
        "not-a-file",
        "blank",
        &format!("{MANIFEST} is not a file"),
        |p| {
            fs::remove_file(p.path(MANIFEST)).unwrap();
            fs::create_dir(p.path(MANIFEST)).unwrap();
        },
    );
    for path in ["experiences", "addons", "experiences/blank/client"] {
        refuse(
            "not-a-folder",
            "blank",
            &format!("{path} is not a folder"),
            |p| {
                fs::remove_dir_all(p.path(path)).unwrap();
                p.write(path, "");
            },
        );
    }
}
