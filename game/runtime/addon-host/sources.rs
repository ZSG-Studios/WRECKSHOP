//! Reads package definition files as text. The embedded packages and a package
//! folder produce the same `Sources`, so both share all later validation.
use crate::shared::schemas::parse;
use serde::de::DeserializeOwned;
use std::{
    collections::BTreeMap,
    fs::{self, File, FileType},
    io::{self, ErrorKind, Read},
    path::Path,
};

/// Stage 0 bound for one manifest or profile. Review it with the package limits.
pub(super) const FILE_LIMIT: u64 = 65_536;

const EXPERIENCE_FILES: [&str; 4] = [
    "experience.toml",
    "shared/profile.toml",
    "client/profile.toml",
    "server/profile.toml",
];
const ADDON_FILES: [&str; 3] = ["addon.toml", "client/profile.toml", "server/profile.toml"];

/// Definition files by path relative to the package root, with `/` separators.
#[derive(Default)]
pub(super) struct Sources {
    pub(super) experiences: Vec<String>,
    pub(super) addons: Vec<String>,
    files: BTreeMap<String, String>,
}

impl Sources {
    /// The definitions compiled into the program. `--catalog` lists exactly these.
    pub(super) fn embedded() -> Self {
        let mut sources = Self::default();
        macro_rules! embed {
            ($kind:ident, $folder:expr, $($file:literal),+) => {
                $(sources.files.insert(
                    concat!($folder, "/", $file).to_owned(),
                    include_str!(concat!(
                        env!("CARGO_MANIFEST_DIR"),
                        "/../",
                        $folder,
                        "/",
                        $file
                    ))
                    .to_owned(),
                );)+
                sources.$kind.push($folder.to_owned());
            };
        }
        // The same language IDs as tools/addons/catalog.psd1.
        macro_rules! movement {
            ($($language:literal),+) => {
                $(embed!(
                    addons,
                    concat!("addons/", $language, "/movement"),
                    "addon.toml",
                    "client/profile.toml",
                    "server/profile.toml"
                );)+
            };
        }
        embed!(
            experiences,
            "experiences/movement",
            "experience.toml",
            "shared/profile.toml",
            "client/profile.toml",
            "server/profile.toml"
        );
        movement!(
            "rust",
            "c",
            "cpp",
            "zig",
            "odin",
            "c3",
            "assemblyscript",
            "csharp",
            "luau",
            "javascript",
            "typescript"
        );
        sources
    }

    /// Reads `experiences/*/` and `addons/*/*/` below `root`. Links are refused
    /// below `root`, while the path up to it may contain them.
    pub(super) fn open(root: &Path) -> Result<Self, String> {
        let mut sources = Self::default();
        for folder in folders(root, "experiences")? {
            sources.add(root, &folder, &EXPERIENCE_FILES)?;
            sources.experiences.push(folder);
        }
        // An experience may use no addons, so their folder is optional.
        if is_folder(root, "addons")? {
            for language in folders(root, "addons")? {
                for folder in folders(root, &language)? {
                    sources.add(root, &folder, &ADDON_FILES)?;
                    sources.addons.push(folder);
                }
            }
        }
        Ok(sources)
    }

    /// Absent files are left out here and named by `read`.
    fn add(&mut self, root: &Path, folder: &str, files: &[&str]) -> Result<(), String> {
        for file in files {
            if let Some((parent, _)) = file.rsplit_once('/')
                && !is_folder(root, &format!("{folder}/{parent}"))?
            {
                continue;
            }
            let path = format!("{folder}/{file}");
            if let Some(text) = read_text(root, &path)? {
                self.files.insert(path, text);
            }
        }
        Ok(())
    }

    pub(super) fn read<T: DeserializeOwned>(&self, folder: &str, file: &str) -> Result<T, String> {
        let path = format!("{folder}/{file}");
        let text = self
            .files
            .get(&path)
            .ok_or_else(|| format!("missing file {path}"))?;
        parse(&path, text)
    }
}

/// The type of an entry, or `None` if it is absent. Junctions count as links.
fn entry_type(root: &Path, path: &str) -> Result<Option<FileType>, String> {
    match fs::symlink_metadata(root.join(path)) {
        Ok(metadata) if metadata.file_type().is_symlink() => Err(format!("{path} is a link")),
        Ok(metadata) => Ok(Some(metadata.file_type())),
        Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
        Err(error) => Err(format!("{path}: {error}")),
    }
}

/// Whether a folder exists. Anything else in its place is refused.
fn is_folder(root: &Path, path: &str) -> Result<bool, String> {
    match entry_type(root, path)? {
        Some(kind) if kind.is_dir() => Ok(true),
        Some(_) => Err(format!("{path} is not a folder")),
        None => Ok(false),
    }
}

/// Paths of the folders directly inside `path`, in name order.
fn folders(root: &Path, path: &str) -> Result<Vec<String>, String> {
    if !is_folder(root, path)? {
        return Err(format!("missing folder {path}"));
    }
    let failed = |error: io::Error| format!("{path}: {error}");
    let mut found = Vec::new();
    for entry in fs::read_dir(root.join(path)).map_err(failed)? {
        let name = entry
            .map_err(failed)?
            .file_name()
            .into_string()
            .map_err(|name| format!("{path}: {name:?} is not UTF-8"))?;
        let child = format!("{path}/{name}");
        if entry_type(root, &child)?.is_some_and(|kind| kind.is_dir()) {
            found.push(child);
        }
    }
    found.sort();
    Ok(found)
}

fn read_text(root: &Path, path: &str) -> Result<Option<String>, String> {
    match entry_type(root, path)? {
        Some(kind) if kind.is_file() => {}
        Some(_) => return Err(format!("{path} is not a file")),
        None => return Ok(None),
    }
    let file = File::open(root.join(path)).map_err(|error| format!("{path}: {error}"))?;
    read_limited(file, path).map(Some)
}

/// Reads at most one byte past the limit, which is enough to refuse the file.
pub(super) fn read_limited(input: impl Read, path: &str) -> Result<String, String> {
    let mut bytes = Vec::new();
    input
        .take(FILE_LIMIT + 1)
        .read_to_end(&mut bytes)
        .map_err(|error| format!("{path}: {error}"))?;
    if bytes.len() as u64 > FILE_LIMIT {
        return Err(format!("{path} exceeds size limit"));
    }
    String::from_utf8(bytes).map_err(|_| format!("{path} is not UTF-8"))
}
