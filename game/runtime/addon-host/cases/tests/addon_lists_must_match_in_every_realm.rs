#[test]
fn addon_lists_must_match_in_every_realm() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    const CLIENT: &str = "experiences/blank/client/profile.toml";
    const SERVER: &str = "experiences/blank/server/profile.toml";
    let set = |packages: &Packages, paths: &[&str], addons: &str| {
        for path in paths {
            packages.replace(path, "addons = []", &format!("addons = [{addons}]"));
        }
    };
    let every = [MANIFEST, CLIENT, SERVER];
    refuse(
        "absent-addon",
        "blank",
        "experience blank: missing addon absent-rust",
        |p| set(p, &every, "\"absent-rust\""),
    );
    refuse(
        "undeclared-addon",
        "blank",
        "experience blank: client selects undeclared addon movement-rust",
        |p| set(p, &[CLIENT], "\"movement-rust\""),
    );
    refuse(
        "unused-addon",
        "blank",
        "experience blank: addon movement-rust is in neither realm",
        |p| set(p, &[MANIFEST], "\"movement-rust\""),
    );
    refuse(
        "repeated-addon",
        "blank",
        "experience blank: experience lists addon movement-rust twice",
        |p| set(p, &every, "\"movement-rust\", \"movement-rust\""),
    );
    // Declared once, so only the repeated realm entry is wrong.
    for (realm, path) in [("client", CLIENT), ("server", SERVER)] {
        refuse(
            &format!("repeated-{realm}"),
            "blank",
            &format!("experience blank: {realm} lists addon movement-rust twice"),
            |p| {
                set(p, &[MANIFEST], "\"movement-rust\"");
                set(p, &[path], "\"movement-rust\", \"movement-rust\"");
            },
        );
    }

    // The accepted twin: the same addon declared once and used in both realms.
    let packages = Packages::new("declared-addon");
    set(&packages, &every, "\"movement-rust\"");
    let addons = vec!["movement-rust".to_owned()];
    assert_eq!(
        packages.select("blank"),
        Ok(Selection {
            experience: "blank".into(),
            mode: None,
            client: addons.clone(),
            server: addons,
        })
    );
}
