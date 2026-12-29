#[test]
fn inconsistent_packages_are_refused_by_name() {
    refuse(
        "wrong-realm",
        "blank",
        "experiences/blank/client/profile.toml: realm server",
        |p| {
            p.replace(
                "experiences/blank/client/profile.toml",
                "\"client\"",
                "\"server\"",
            );
        },
    );
    refuse(
        "missing-profile",
        "blank",
        "missing file experiences/blank/server/profile.toml",
        |p| fs::remove_file(p.path("experiences/blank/server/profile.toml")).unwrap(),
    );
    refuse(
        "missing-manifest",
        "blank",
        "missing file experiences/second/experience.toml",
        |p| fs::create_dir(p.path("experiences/second")).unwrap(),
    );
    for (folder, id, reason) in [
        (
            "reserved",
            "none",
            "experiences/reserved: ID none is reserved",
        ),
        ("unnamed", "", "experiences/unnamed: empty ID"),
        ("second", "blank", "duplicate package ID blank"),
    ] {
        refuse(folder, "blank", reason, |p| {
            for file in [
                "experience.toml",
                "shared/profile.toml",
                "client/profile.toml",
                "server/profile.toml",
            ] {
                let text = fs::read_to_string(p.path(&format!("experiences/blank/{file}")));
                p.write(&format!("experiences/{folder}/{file}"), text.unwrap());
            }
            p.replace(
                &format!("experiences/{folder}/experience.toml"),
                "id = \"blank\"",
                &format!("id = \"{id}\""),
            );
        });
    }

    const ADDON: &str = "addons/rust/movement/addon.toml";
    for (name, path, old, new, reason) in [
        (
            "shared-id",
            ADDON,
            "movement-rust",
            "blank",
            "duplicate package ID blank",
        ),
        (
            "addon-language",
            ADDON,
            "language = \"rust\"",
            "language = \"c\"",
            "addons/rust/movement/addon.toml: language c differs from its folder",
        ),
        (
            "addon-profile",
            ADDON,
            "client/profile.toml",
            "../profile.toml",
            "addons/rust/movement/addon.toml: client profile ../profile.toml",
        ),
        (
            "addon-realm",
            "addons/rust/movement/server/profile.toml",
            "\"server\"",
            "\"client\"",
            "addons/rust/movement/server/profile.toml: realm client",
        ),
        (
            "addon-module",
            "addons/rust/movement/client/profile.toml",
            "shared/src",
            "other/src",
            "addons/rust/movement/client/profile.toml: module other/src, expected shared/src",
        ),
        (
            "malformed-addon",
            ADDON,
            "id = ",
            "id ",
            "addons/rust/movement/addon.toml: TOML parse error at line 1, column 4",
        ),
    ] {
        refuse(name, "blank", reason, |p| p.replace(path, old, new));
    }
    // All three files agree, so only the fixed path can refuse them.
    for (name, module) in [("shared-parent", "../outside"), ("shared-root", "/outside")] {
        let reason = format!("{ADDON}: shared {module}, expected shared/src");
        refuse(name, "blank", &reason, |p| {
            for path in [
                ADDON,
                "addons/rust/movement/client/profile.toml",
                "addons/rust/movement/server/profile.toml",
            ] {
                p.replace(path, "shared/src", module);
            }
        });
    }
}
