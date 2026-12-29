#[test]
fn live_project_selects_only_requested_export() {
    use crate::runtime::selection::resolve_in;
    let packages = live_packages("live-selection");
    let exports = packages.path("exports");
    let resolve = |id: &str| resolve_in(&packages.0, &exports, id);

    let blank = resolve("blank").unwrap();
    assert_eq!(blank.selection, no_guests());
    assert!(blank.module.is_none());
    assert_eq!(blank.inputs.len(), 4);
    assert_eq!(resolve("absent").unwrap_err(), "unknown experience absent");
    assert!(resolve("movement").unwrap_err().contains("addon.wasm"));

    // Minimal Wasm header for byte identity only. No guest is instantiated here.
    let path = "exports/addons/rust/movement/addon.wasm";
    packages.write(path, b"\0asm\x01\0\0\0");
    let project = resolve("movement").unwrap();
    let module = project.module.unwrap();
    assert_eq!(project.selection.client, ["movement-rust"]);
    assert_eq!(project.selection.server, ["movement-rust"]);
    assert_eq!(module.id, "movement-rust");
    assert_eq!(module.version, "0.1.0");
    assert!(module.requested.is_empty());

    let profile = "addons/rust/movement/server/profile.toml";
    packages.write(profile, fs::read(repository().join(profile)).unwrap());
    let declared = resolve("movement").unwrap().module.unwrap();
    assert_eq!(declared.requested, ["movement", "read_x", "contact"]);
    packages.replace(
        profile,
        r#"["movement", "read_x", "contact"]"#,
        r#"["contact"]"#,
    );
    let revised = resolve("movement").unwrap().module.unwrap();
    assert_eq!(revised.requested, ["contact"]);
    assert_eq!(revised.digest, module.digest);
    assert_eq!(module.path, packages.path(path));
    assert_eq!(project.inputs.len(), 8);
    assert_eq!(project.inputs.last(), Some(&module.path));
    assert_eq!(
        module.digest,
        [
            0x93, 0xa4, 0x4b, 0xbb, 0x96, 0xc7, 0x51, 0x21, 0x8e, 0x4c, 0x00, 0xd4, 0x79, 0xe4,
            0xc1, 0x43, 0x58, 0x12, 0x2a, 0x38, 0x9a, 0xcc, 0xa1, 0x62, 0x05, 0xb1, 0xe4, 0xd0,
            0xdc, 0x5f, 0x94, 0x76,
        ]
    );
    packages.write(path, b"");
    assert!(resolve("movement").unwrap_err().contains("expected 1..="));
    assert_eq!(module.bytes.as_slice(), b"\0asm\x01\0\0\0");
    assert!(resolve("blank").unwrap().module.is_none());
}
