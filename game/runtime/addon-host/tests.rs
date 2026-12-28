use super::{
    sources::{FILE_LIMIT, read_limited},
    *,
};
use std::{
    fs,
    io::{self, Read},
    process,
};

const LANGUAGES: [&str; 9] = [
    "assemblyscript",
    "c",
    "c3",
    "cpp",
    "csharp",
    "luau",
    "odin",
    "rust",
    "zig",
];

/// A disposable package folder with a valid `blank` and `movement-rust`.
struct Packages(PathBuf);

impl Packages {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("addon-host-{}-{name}", process::id()));
        fs::create_dir_all(&root).unwrap();
        let packages = Self(root);
        for (path, text) in [
            (
                "experiences/blank/experience.toml",
                "id = \"blank\"\nversion = \"0.1.0\"\ngame_mode = \"none\"\naddons = []\n",
            ),
            (
                "experiences/blank/shared/profile.toml",
                "game_mode = \"none\"\n",
            ),
            (
                "experiences/blank/client/profile.toml",
                "realm = \"client\"\naddons = []\n",
            ),
            (
                "experiences/blank/server/profile.toml",
                "realm = \"server\"\naddons = []\n",
            ),
            (
                "addons/rust/movement/addon.toml",
                "id = \"movement-rust\"\nversion = \"0.1.0\"\nlanguage = \"rust\"\nshared = \"shared/src\"\nclient = \"client/profile.toml\"\nserver = \"server/profile.toml\"\n",
            ),
            (
                "addons/rust/movement/client/profile.toml",
                "realm = \"client\"\nmodule = \"shared/src\"\n",
            ),
            (
                "addons/rust/movement/server/profile.toml",
                "realm = \"server\"\nmodule = \"shared/src\"\n",
            ),
        ] {
            packages.write(path, text);
        }
        packages
    }

    fn path(&self, path: &str) -> PathBuf {
        path.split('/')
            .fold(self.0.clone(), |full, part| full.join(part))
    }

    fn write(&self, path: &str, content: impl AsRef<[u8]>) {
        let path = self.path(path);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, content).unwrap();
    }

    fn replace(&self, path: &str, old: &str, new: &str) {
        let text = fs::read_to_string(self.path(path)).unwrap();
        assert!(text.contains(old), "{path} has no {old}");
        self.write(path, text.replace(old, new));
    }

    fn select(&self, id: &str) -> Result<Selection, String> {
        Catalog::open(&self.0)?.select(id)
    }

    /// The unchanged packages must pass first, so a refusal has one cause.
    fn assert_valid(&self) {
        assert_eq!(self.select("blank"), Ok(no_guests()));
    }

    fn assert_refused(&self, id: &str, reason: &str) {
        let error = self.select(id).unwrap_err();
        assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
    }
}

impl Drop for Packages {
    fn drop(&mut self) {
        // Removes a junction itself, never its target.
        let removed = fs::remove_dir_all(&self.0);
        if !std::thread::panicking() {
            removed.unwrap();
        }
    }
}

fn repository() -> &'static Path {
    Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap()
}

fn no_guests() -> Selection {
    Selection {
        experience: "blank".into(),
        mode: None,
        client: Vec::new(),
        server: Vec::new(),
    }
}

/// Runs one refusal: check the valid packages, apply the edit, require the reason.
fn refuse(name: &str, id: &str, reason: &str, edit: impl FnOnce(&Packages)) {
    let packages = Packages::new(name);
    packages.assert_valid();
    edit(&packages);
    packages.assert_refused(id, reason);
}

#[cfg(windows)]
fn link_folder(target: &Path, link: &Path) {
    // A junction needs no extra rights, unlike a symbolic link.
    let output = process::Command::new("cmd")
        .args(["/C", "mklink", "/J"])
        .args([link, target])
        .output()
        .unwrap();
    assert!(output.status.success(), "{output:?}");
}

#[cfg(unix)]
fn link_folder(target: &Path, link: &Path) {
    std::os::unix::fs::symlink(target, link).unwrap();
}

#[test]
fn distinct_realms_cover_only_declared_and_available_addons() {
    fn movement(catalog: &mut Catalog) -> &mut ExperiencePackage {
        catalog.experiences.get_mut("movement").unwrap()
    }
    let mut catalog = Catalog::builtin().unwrap();
    movement(&mut catalog).server.addons = vec!["movement-c".into()];
    assert_eq!(
        catalog.select("movement").unwrap_err(),
        "experience movement: server selects undeclared addon movement-c"
    );

    movement(&mut catalog)
        .manifest
        .addons
        .push("movement-c".into());
    catalog.select("movement").unwrap();
    assert_eq!(
        catalog.describe(Some("movement")).unwrap(),
        "experience movement 0.1.0 | mode movement | client: movement-rust | server: movement-c"
    );

    movement(&mut catalog).client.addons.clear();
    assert_eq!(
        catalog.select("movement").unwrap_err(),
        "experience movement: addon movement-rust is in neither realm"
    );
    movement(&mut catalog)
        .client
        .addons
        .push("movement-rust".into());
    catalog.addons.remove("movement-c");
    assert_eq!(
        catalog.select("movement").unwrap_err(),
        "experience movement: missing addon movement-c"
    );
}

#[test]
fn movement_resolves_both_realms_and_all_language_variants() {
    let catalog = Catalog::builtin().unwrap();
    assert_eq!(catalog.experiences.len(), 1);
    assert_eq!(catalog.addons.len(), 9);
    assert_eq!(
        catalog.describe(Some("movement")).unwrap(),
        "experience movement 0.1.0 | mode movement | client and server: movement-rust"
    );
    for language in LANGUAGES {
        let id = format!("movement-{language}");
        assert_eq!(catalog.addons[&id].manifest.language, language);
        assert_eq!(
            catalog.describe(Some(&id)).unwrap(),
            format!("addon {id} 0.1.0 | client and server: addons/{language}/movement/shared/src")
        );
    }
    assert_eq!(
        catalog.describe(Some("movement-unknown")).unwrap_err(),
        "unknown builtin: movement-unknown"
    );
    for id in ["movement-javascript", "movement-typescript"] {
        assert_eq!(
            catalog.describe(Some(id)).unwrap_err(),
            format!("unknown builtin: {id}")
        );
    }
}

#[test]
fn catalog_lists_the_ten_frozen_lines() {
    assert_eq!(
        Catalog::builtin().unwrap().describe(None).unwrap(),
        "movement\n\
         movement-assemblyscript\n\
         movement-c\n\
         movement-c3\n\
         movement-cpp\n\
         movement-csharp\n\
         movement-luau\n\
         movement-odin\n\
         movement-rust\n\
         movement-zig"
    );
}

#[test]
fn folder_and_embedded_movement_definitions_agree() {
    let embedded = Catalog::builtin().unwrap();
    let folder = Catalog::open(repository()).unwrap();
    for id in embedded.experiences.keys().chain(embedded.addons.keys()) {
        assert_eq!(embedded.describe(Some(id)), folder.describe(Some(id)));
    }
}

#[test]
fn blank_selects_no_mode_and_no_addons() {
    let packages = Packages::new("blank");
    packages.assert_valid();
    fs::remove_dir_all(packages.path("addons")).unwrap();
    packages.assert_valid();
}

#[test]
fn blank_is_described_from_its_folder_and_never_replaced() {
    let packages = Packages::new("describe");
    let mut catalog = Catalog::builtin().unwrap();
    assert_eq!(catalog.blank_from.as_deref(), Some(Path::new(".")));
    catalog.blank_from = Some(packages.0.clone());
    let describe = |id| catalog.describe(Some(id));
    assert_eq!(
        describe("blank").unwrap(),
        "experience blank 0.1.0 | mode none | client and server: none"
    );
    // The folder is read only for `blank`.
    assert_eq!(describe("absent").unwrap_err(), "unknown builtin: absent");

    fs::remove_dir_all(packages.path("experiences/blank")).unwrap();
    assert_eq!(describe("blank").unwrap_err(), "unknown experience blank");
    fs::remove_dir_all(packages.path("experiences")).unwrap();
    assert_eq!(describe("blank").unwrap_err(), "missing folder experiences");
}

#[test]
fn opened_catalog_answers_blank_from_itself() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    let packages = Packages::new("opened");
    // A version of its own shows which package answered.
    packages.replace(MANIFEST, "0.1.0", "0.9.0");
    let describe = || Catalog::open(&packages.0).unwrap().describe(Some("blank"));
    assert_eq!(
        describe().unwrap(),
        "experience blank 0.9.0 | mode none | client and server: none"
    );
    fs::remove_dir_all(packages.path("experiences/blank")).unwrap();
    assert_eq!(describe().unwrap_err(), "unknown experience blank");
}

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

#[test]
fn empty_and_unknown_modes_never_become_none() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    const SHARED: &str = "experiences/blank/shared/profile.toml";
    let set = |packages: &Packages, mode: &str| {
        for path in [MANIFEST, SHARED] {
            packages.replace(path, "game_mode = \"none\"", mode);
        }
    };
    refuse("absent", "absent", "unknown experience absent", |_| {});
    refuse(
        "unknown-mode",
        "blank",
        "experience blank: unknown game mode arcade",
        |p| set(p, "game_mode = \"arcade\""),
    );
    refuse(
        "empty-mode",
        "blank",
        "experience blank: empty game mode",
        |p| set(p, "game_mode = \"\""),
    );
    refuse(
        "mode-mismatch",
        "blank",
        "experience blank: game mode none differs from shared profile movement",
        |p| p.replace(SHARED, "none", "movement"),
    );
    for reason in [MANIFEST, "missing field `game_mode`"] {
        refuse("missing-mode", "blank", reason, |p| {
            p.replace(MANIFEST, "game_mode = \"none\"\n", "");
        });
    }
}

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

#[test]
fn definition_reads_stop_one_byte_past_the_limit() {
    // A finite source, so an unbounded read fails here instead of never ending.
    let mut input = io::repeat(b'#').take(131_072);
    assert_eq!(
        read_limited(&mut input, "large.toml").unwrap_err(),
        "large.toml exceeds size limit"
    );
    assert_eq!(131_072 - input.limit(), 65_537);
}

#[test]
fn definition_files_stop_at_the_size_limit() {
    let packages = Packages::new("size");
    for path in [
        "experiences/blank/experience.toml",
        "addons/rust/movement/client/profile.toml",
    ] {
        let text = fs::read_to_string(packages.path(path)).unwrap();
        let padded = |size: usize| format!("{text}{}", "#".repeat(size - text.len()));
        packages.write(path, padded(65_536));
        packages.assert_valid();
        packages.write(path, padded(65_537));
        packages.assert_refused("blank", &format!("{path} exceeds size limit"));
        packages.write(path, text);
    }
    assert_eq!(FILE_LIMIT, 65_536);
}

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

fn live_packages(name: &str) -> Packages {
    let packages = Packages::new(name);
    for file in [
        "experience.toml",
        "shared/profile.toml",
        "client/profile.toml",
        "server/profile.toml",
    ] {
        let path = format!("experiences/movement/{file}");
        packages.write(&path, fs::read(repository().join(&path)).unwrap());
    }
    packages
}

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

#[test]
fn live_project_requires_both_realms_and_exact_rust_dependency() {
    use crate::runtime::selection::resolve_in;
    let packages = live_packages("live-profiles");
    let error = || resolve_in(&packages.0, &packages.path("exports"), "movement").unwrap_err();
    for realm in ["client", "server"] {
        let profile = format!("experiences/movement/{realm}/profile.toml");
        let original = fs::read(packages.path(&profile)).unwrap();
        packages.replace(&profile, "[\"movement-rust\"]", "[]");
        assert!(error().contains("both realm profiles"));
        packages.write(&profile, original);
    }
    let manifest = "addons/rust/movement/addon.toml";
    packages.replace(manifest, "0.1.0", "0.2.0");
    assert!(error().contains("movement-rust@0.1.0"));
    packages.replace(manifest, "0.2.0", "0.1.0");
    packages.replace(manifest, "movement-rust", "other-rust");
    assert!(error().contains("missing addon movement-rust"));
}
