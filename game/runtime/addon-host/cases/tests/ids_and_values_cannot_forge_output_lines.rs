#[test]
fn ids_and_values_cannot_forge_output_lines() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    // TOML text on the left, the escaped text required in the error on the right.
    for (name, id, shown) in [
        ("id-newline", r"bla\nnk", r"bla\nnk"),
        ("id-escape", r"bla\u001bnk", r"bla\u{1b}nk"),
        ("id-upper", "Blank", "Blank"),
        ("id-path", "../blank", "../blank"),
        ("id-letter", "blänk", "blänk"),
    ] {
        let reason = format!("experiences/blank: ID {shown} may use only a-z, 0-9 and -");
        refuse(name, "blank", &reason, |p| {
            p.replace(MANIFEST, "id = \"blank\"", &format!("id = \"{id}\""));
        });
    }
    refuse(
        "addon-id",
        "blank",
        "addons/rust/movement: ID movement_rust may use only a-z, 0-9 and -",
        |p| {
            p.replace(
                "addons/rust/movement/addon.toml",
                "movement-rust",
                "movement_rust",
            );
        },
    );
    refuse(
        "realm-newline",
        "blank",
        r"experiences/blank/client/profile.toml: realm a\nb, expected client",
        |p| {
            p.replace(
                "experiences/blank/client/profile.toml",
                "\"client\"",
                r#""a\nb""#,
            );
        },
    );
    refuse(
        "mode-newline",
        "blank",
        r"experience blank: unknown game mode a\nb",
        |p| {
            for path in [MANIFEST, "experiences/blank/shared/profile.toml"] {
                p.replace(path, "\"none\"", r#""a\nb""#);
            }
        },
    );

    let packages = Packages::new("version-newline");
    packages.replace(MANIFEST, "0.1.0", r"0\n1");
    assert_eq!(
        Catalog::open(&packages.0)
            .unwrap()
            .describe(Some("blank"))
            .unwrap(),
        r"experience blank 0\n1 | mode none | client and server: none"
    );
}
