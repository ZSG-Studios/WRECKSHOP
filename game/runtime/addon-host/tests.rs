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

/// Links a file the way WSL does. A Windows symbolic link needs a privilege or
/// Developer Mode, and a junction only links folders. Like both, this link has
/// the name surrogate bit that `FileType::is_symlink` tests. Windows programs
/// cannot follow it.
#[cfg(windows)]
fn link_file(target: &Path, link: &Path) {
    use std::{
        ffi::c_void,
        os::windows::{fs::MetadataExt, io::AsRawHandle},
        ptr,
    };

    const FSCTL_SET_REPARSE_POINT: u32 = 0x0009_00A4;
    const IO_REPARSE_TAG_LX_SYMLINK: u32 = 0xA000_001D;
    const FILE_ATTRIBUTE_DIRECTORY: u32 = 0x10;
    const FILE_ATTRIBUTE_REPARSE_POINT: u32 = 0x400;

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn DeviceIoControl(
            device: *mut c_void,
            code: u32,
            input: *const c_void,
            input_size: u32,
            output: *mut c_void,
            output_size: u32,
            returned: *mut u32,
            overlapped: *mut c_void,
        ) -> i32;
    }

    // Tag, data length, reserved, then the data: layout version 2 and the target.
    let target = target.to_str().unwrap().as_bytes();
    let length = u16::try_from(4 + target.len()).unwrap();
    let mut buffer = IO_REPARSE_TAG_LX_SYMLINK.to_le_bytes().to_vec();
    buffer.extend(length.to_le_bytes());
    buffer.extend([0; 2]);
    buffer.extend(2_u32.to_le_bytes());
    buffer.extend(target);

    let file = fs::File::create_new(link).unwrap();
    let mut returned = 0;
    // SAFETY: The file handle and the input buffer stay valid for this
    // synchronous call. No output buffer is passed.
    let set = unsafe {
        DeviceIoControl(
            file.as_raw_handle(),
            FSCTL_SET_REPARSE_POINT,
            buffer.as_ptr().cast(),
            buffer.len().try_into().unwrap(),
            ptr::null_mut(),
            0,
            &mut returned,
            ptr::null_mut(),
        )
    };
    let error = io::Error::last_os_error();
    assert!(set != 0, "file link not created: {error}");
    drop(file);

    // A linked file, not a folder. A hard link has no reparse point.
    let attributes = fs::symlink_metadata(link).unwrap().file_attributes();
    assert_eq!(
        attributes & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY),
        FILE_ATTRIBUTE_REPARSE_POINT
    );
}

#[cfg(unix)]
fn link_file(target: &Path, link: &Path) {
    std::os::unix::fs::symlink(target, link).unwrap();
}

include!("cases/tests/distinct_realms_cover_only_declared_and_available_addons.rs");

include!("cases/tests/movement_resolves_both_realms_and_all_language_variants.rs");

include!("cases/tests/catalog_lists_the_ten_frozen_lines.rs");

include!("cases/tests/folder_and_embedded_movement_definitions_agree.rs");

include!("cases/tests/blank_selects_no_mode_and_no_addons.rs");

include!("cases/tests/blank_is_described_from_its_folder_and_never_replaced.rs");

include!("cases/tests/opened_catalog_answers_blank_from_itself.rs");

include!("cases/tests/ids_and_values_cannot_forge_output_lines.rs");

include!("cases/tests/empty_and_unknown_modes_never_become_none.rs");

include!("cases/tests/addon_lists_must_match_in_every_realm.rs");

include!("cases/tests/inconsistent_packages_are_refused_by_name.rs");

include!("cases/tests/unreadable_entries_are_refused_by_name.rs");

include!("cases/tests/definition_reads_stop_one_byte_past_the_limit.rs");

include!("cases/tests/definition_files_stop_at_the_size_limit.rs");

include!("cases/tests/links_below_the_package_root_are_refused.rs");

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

include!("cases/tests/live_project_selects_only_requested_export.rs");

include!("cases/tests/live_project_requires_both_realms_and_exact_rust_dependency.rs");
