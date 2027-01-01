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

    // A linked file is its own case: the folder links above do not prove it.
    refuse(
        "linked-file",
        "blank",
        "experiences/blank/experience.toml is a link",
        |p| {
            let link = p.path("experiences/blank/experience.toml");
            let target = p.path("outside.toml");
            fs::rename(&link, &target).unwrap();
            link_file(&target, &link);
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
