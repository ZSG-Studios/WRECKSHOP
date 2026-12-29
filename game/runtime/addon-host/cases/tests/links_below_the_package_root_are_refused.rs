#[test]
fn links_below_the_package_root_are_refused() {
    for path in [
        "experiences",
        "experiences/blank",
        "experiences/blank/client",
        "addons",
        "addons/rust",
        "addons/rust/movement",
        "addons/rust/movement/server",
    ] {
        // Only the link differs: its target is the same valid folder, moved outside.
        refuse("linked", "blank", &format!("{path} is a link"), |p| {
            let target = p.path("outside");
            fs::rename(p.path(path), &target).unwrap();
            link_folder(&target, &p.path(path));
            assert!(fs::read_dir(p.path(path)).unwrap().next().is_some());
        });
    }

    // Windows may need extra rights to create a file link.
    #[cfg(unix)]
    refuse(
        "linked-file",
        "blank",
        "experiences/blank/experience.toml is a link",
        |p| {
            let link = p.path("experiences/blank/experience.toml");
            fs::rename(&link, p.path("outside.toml")).unwrap();
            std::os::unix::fs::symlink(p.path("outside.toml"), link).unwrap();
        },
    );

    // The path up to the package root may contain links.
    let packages = Packages::new("linked-root");
    let link = packages.path("link");
    link_folder(&packages.0, &link);
    assert_eq!(
        Catalog::open(&link).unwrap().select("blank"),
        Ok(no_guests())
    );
}
