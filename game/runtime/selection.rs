//! Resolve a local development project before changing the active session.
//! This layer identifies the selected export. The worker owns Wasm instantiation.
use super::{
    addon_host::{Catalog, Selection},
    bindings::live::MAX_MODULE_BYTES,
};
use sha2::{Digest, Sha256};
use std::{
    env,
    fs::{self, File},
    io::Read,
    path::{Path, PathBuf},
};

#[derive(Debug)]
pub struct Project {
    pub selection: Selection,
    /// Selected package definitions followed by the export, if any.
    pub inputs: Vec<PathBuf>,
    pub module: Option<Module>,
}

#[derive(Debug)]
pub struct Module {
    pub id: String,
    pub version: String,
    /// Names declared by the selected server profile, before policy evaluation.
    pub requested: Vec<String>,
    pub path: PathBuf,
    pub bytes: Vec<u8>,
    pub digest: [u8; 32],
}

/// The development launcher starts in the project root. A selected validation
/// slot has its own exports and must never silently use the primary build.
pub fn resolve(experience: &str) -> Result<Project, String> {
    let root = env::current_dir().map_err(|e| format!("project root: {e}"))?;
    let mut data = root.join(".data");
    if let Some(slot) = env::var_os("WRECKSHOP_VALIDATION_SLOT") {
        let label = slot.to_str().ok_or("invalid validation slot")?;
        if label.len() > 24
            || !label.starts_with(|c: char| c.is_ascii_lowercase())
            || label.split('-').any(|part| {
                part.is_empty()
                    || !part
                        .bytes()
                        .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit())
            })
        {
            return Err("invalid validation slot".into());
        }
        data = data.join("tmp").join(format!("validation-{label}"));
    }
    resolve_in(&root, &data.join("exports"), experience)
}

/// Use the project catalog, including its realm and dependency checks. Never
/// substitute the embedded catalog or search another export root on failure.
pub fn resolve_in(root: &Path, exports: &Path, experience: &str) -> Result<Project, String> {
    let catalog = Catalog::open(root)?;
    let selection = catalog.select(experience)?;
    let (folder, definition) = catalog
        .experience_definition(experience)
        .ok_or_else(|| format!("missing experience {experience}"))?;
    let base = root.join(folder);
    let mut inputs = [
        "experience.toml",
        "shared/profile.toml",
        "client/profile.toml",
        "server/profile.toml",
    ]
    .map(|file| base.join(file))
    .to_vec();
    let module = match experience {
        "blank" if selection.mode.is_none() && definition.addons.is_empty() => None,
        "blank" => return Err("blank requires no mode or addons".into()),
        "movement" => {
            const ID: &str = "movement-rust";
            if selection.mode.as_deref() != Some("movement")
                || definition.addons.as_slice() != [ID]
                || selection.client.as_slice() != [ID]
                || selection.server.as_slice() != [ID]
            {
                return Err(
                    "movement requires movement-rust in the manifest and both realm profiles"
                        .into(),
                );
            }
            let (folder, addon, requested) = catalog
                .addon_definition(ID)
                .ok_or_else(|| format!("missing addon {ID}"))?;
            if addon.language != "rust"
                || addon.version != "0.1.0"
                || folder != "addons/rust/movement"
            {
                return Err(format!(
                    "expected {ID}@0.1.0 in addons/rust/movement, found {}@{} in {folder}",
                    addon.language, addon.version
                ));
            }
            let package = root.join(folder);
            inputs.extend(
                ["addon.toml", &addon.client, &addon.server].map(|file| package.join(file)),
            );
            let path = exports.join(folder).join("addon.wasm");
            let bytes = read_module(root, &path)?;
            inputs.push(path.clone());
            Some(Module {
                id: addon.id.clone(),
                version: addon.version.clone(),
                requested: requested.to_vec(),
                path,
                digest: Sha256::digest(&bytes).into(),
                bytes,
            })
        }
        _ => return Err(format!("unsupported live experience {experience}")),
    };
    Ok(Project {
        selection,
        inputs,
        module,
    })
}

/// The export must be a file reached without a link below `root`, so a junction
/// cannot substitute another build's module. The path up to `root` may contain
/// links, as for package definitions. Junctions count as links.
fn read_module(root: &Path, path: &Path) -> Result<Vec<u8>, String> {
    let failure = |e: std::io::Error| format!("movement-rust {}: {e}", path.display());
    let refused = |at: &Path, why: &str| format!("movement-rust {} {why}", at.display());
    let below = path
        .strip_prefix(root)
        .map_err(|_| refused(path, "is outside the project root"))?;
    let mut at = root.to_path_buf();
    let mut is_file = false;
    for part in below.components() {
        at.push(part);
        let kind = fs::symlink_metadata(&at).map_err(failure)?.file_type();
        if kind.is_symlink() {
            return Err(refused(&at, "is a link"));
        }
        is_file = kind.is_file();
    }
    if !is_file {
        return Err(refused(path, "is not a file"));
    }
    let file = File::open(path).map_err(failure)?;
    let mut bytes = Vec::new();
    file.take(MAX_MODULE_BYTES as u64 + 1)
        .read_to_end(&mut bytes)
        .map_err(failure)?;
    if !(1..=MAX_MODULE_BYTES).contains(&bytes.len()) {
        return Err(format!(
            "movement-rust {}: expected 1..={MAX_MODULE_BYTES} bytes",
            path.display()
        ));
    }
    Ok(bytes)
}

#[cfg(test)]
mod tests {
    #[cfg(windows)]
    include!("cases/selection/a_linked_export_is_refused.rs");
}
