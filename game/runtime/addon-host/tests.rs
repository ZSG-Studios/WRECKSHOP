use super::{sources::FILE_LIMIT, *};
use std::{fs, path::PathBuf, process};

const LANGUAGES: [&str; 11] = [
    "assemblyscript",
    "c",
    "c3",
    "cpp",
    "csharp",
    "javascript",
    "luau",
    "odin",
    "rust",
    "typescript",
    "zig",
];

/// A disposable package folder with a valid `blank` and `movement-rust`.
struct Packages(PathBuf);

impl Packages {
    fn new(name: &str) -> Self {
        let root = repository()
            .join(".data")
            .join("tmp")
            .join(format!("addon-host-{}-{name}", process::id()));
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

    fn write(&self, path: &str, text: &str) {
        let path = self.path(path);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, text).unwrap();
    }

    fn replace(&self, path: &str, old: &str, new: &str) {
        let text = fs::read_to_string(self.path(path)).unwrap();
        assert!(text.contains(old), "{path} has no {old}");
        self.write(path, &text.replace(old, new));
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
    assert_eq!(catalog.addons.len(), 11);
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
}

#[test]
fn catalog_lists_the_twelve_frozen_lines() {
    assert_eq!(
        Catalog::builtin().unwrap().describe(None).unwrap(),
        "movement\n\
         movement-assemblyscript\n\
         movement-c\n\
         movement-c3\n\
         movement-cpp\n\
         movement-csharp\n\
         movement-javascript\n\
         movement-luau\n\
         movement-odin\n\
         movement-rust\n\
         movement-typescript\n\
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
    let catalog = Catalog::builtin().unwrap();
    let describe = |id| catalog.describe_from(&packages.0, Some(id));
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
    for reason in [MANIFEST, "game_mode"] {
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
                p.write(&format!("experiences/{folder}/{file}"), &text.unwrap());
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
            "addons/rust/movement/client/profile.toml: module other/src differs from shared shared/src",
        ),
        (
            "malformed-addon",
            ADDON,
            "id = ",
            "id ",
            "addons/rust/movement/addon.toml",
        ),
    ] {
        refuse(name, "blank", reason, |p| p.replace(path, old, new));
    }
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
        packages.write(path, &padded(65_536));
        packages.assert_valid();
        packages.write(path, &padded(65_537));
        packages.assert_refused("blank", &format!("{path} exceeds size limit"));
        packages.write(path, &text);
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
