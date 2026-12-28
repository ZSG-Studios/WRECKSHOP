//! Resolves package definitions. Selecting a package never starts a guest or a session.
mod sources;
#[cfg(test)]
mod tests;

use crate::shared::{
    addons::{Addon, ModuleProfile},
    experiences::{Experience, RealmProfile},
    gamemodes::GameMode,
};
use bevy::prelude::Resource;
use sources::Sources;
use std::{
    collections::BTreeMap,
    path::{Path, PathBuf},
};

/// Reserved for an experience that selects no mode.
const NO_MODE: &str = "none";

/// The guest-free experience. It stays out of the embedded list and is read
/// from its package folder.
const BLANK: &str = "blank";

/// Where every addon keeps its shared sources.
const SHARED_MODULE: &str = "shared/src";

pub struct Catalog {
    addons: BTreeMap<String, AddonPackage>,
    experiences: BTreeMap<String, ExperiencePackage>,
    /// Folder that holds `blank`. Set only for the embedded packages.
    blank_from: Option<PathBuf>,
}

struct AddonPackage {
    folder: String,
    manifest: Addon,
    requested: Vec<String>,
}

#[derive(serde::Deserialize)]
struct ServerProfile {
    #[serde(flatten)]
    module: ModuleProfile,
    #[serde(default)]
    requests: Vec<String>,
}

struct ExperiencePackage {
    folder: String,
    manifest: Experience,
    mode: GameMode,
    client: RealmProfile,
    server: RealmProfile,
}

/// The validated choices of one experience. Only `Catalog::select` creates it.
#[derive(Resource, Debug, PartialEq, Eq)]
pub struct Selection {
    pub experience: String,
    pub mode: Option<String>,
    pub client: Vec<String>,
    pub server: Vec<String>,
}

impl AddonPackage {
    fn read(sources: &Sources, folder: &str) -> Result<Self, String> {
        let manifest: Addon = sources.read(folder, "addon.toml")?;
        // Packages live in addons/<language>/<type>.
        if folder.split('/').nth(1) != Some(manifest.language.as_str()) {
            return Err(format!(
                "{folder}/addon.toml: language {} differs from its folder",
                manifest.language.escape_debug()
            ));
        }
        if manifest.shared != SHARED_MODULE {
            return Err(format!(
                "{folder}/addon.toml: shared {}, expected {SHARED_MODULE}",
                manifest.shared.escape_debug()
            ));
        }
        let mut requested = Vec::new();
        for (realm, declared) in [("client", &manifest.client), ("server", &manifest.server)] {
            let file = format!("{realm}/profile.toml");
            if *declared != file {
                return Err(format!(
                    "{folder}/addon.toml: {realm} profile {}, expected {file}",
                    declared.escape_debug()
                ));
            }
            let profile: ModuleProfile = if realm == "server" {
                let server: ServerProfile = sources.read(folder, &file)?;
                requested = server.requests;
                server.module
            } else {
                sources.read(folder, &file)?
            };
            check_realm(folder, realm, &profile.realm)?;
            if profile.module != SHARED_MODULE {
                return Err(format!(
                    "{folder}/{file}: module {}, expected {SHARED_MODULE}",
                    profile.module.escape_debug()
                ));
            }
        }
        Ok(Self {
            folder: folder.to_owned(),
            manifest,
            requested,
        })
    }
}

impl ExperiencePackage {
    fn read(sources: &Sources, folder: &str) -> Result<Self, String> {
        let profile = |realm: &str| -> Result<RealmProfile, String> {
            let profile: RealmProfile = sources.read(folder, &format!("{realm}/profile.toml"))?;
            check_realm(folder, realm, &profile.realm)?;
            Ok(profile)
        };
        Ok(Self {
            folder: folder.to_owned(),
            manifest: sources.read(folder, "experience.toml")?,
            mode: sources.read(folder, "shared/profile.toml")?,
            client: profile("client")?,
            server: profile("server")?,
        })
    }
}

fn check_realm(folder: &str, expected: &str, actual: &str) -> Result<(), String> {
    if actual == expected {
        return Ok(());
    }
    Err(format!(
        "{folder}/{expected}/profile.toml: realm {}, expected {expected}",
        actual.escape_debug()
    ))
}

impl Catalog {
    /// The packages compiled into the program.
    pub fn builtin() -> Result<Self, String> {
        let mut catalog = Self::from_sources(&Sources::embedded())?;
        for id in catalog.experiences.keys() {
            catalog.select(id)?;
        }
        catalog.blank_from = Some(PathBuf::from("."));
        Ok(catalog)
    }

    /// The packages in `root/experiences` and `root/addons`.
    pub fn open(root: &Path) -> Result<Self, String> {
        Self::from_sources(&Sources::open(root)?)
    }

    /// Indexes packages by the ID in the manifest, never by folder name.
    fn from_sources(sources: &Sources) -> Result<Self, String> {
        let mut catalog = Self {
            addons: BTreeMap::new(),
            experiences: BTreeMap::new(),
            blank_from: None,
        };
        for folder in &sources.experiences {
            let package = ExperiencePackage::read(sources, folder)?;
            let id = catalog.unused_id(folder, &package.manifest.id)?;
            catalog.experiences.insert(id, package);
        }
        for folder in &sources.addons {
            let package = AddonPackage::read(sources, folder)?;
            let id = catalog.unused_id(folder, &package.manifest.id)?;
            catalog.addons.insert(id, package);
        }
        Ok(catalog)
    }

    fn unused_id(&self, folder: &str, id: &str) -> Result<String, String> {
        if id.is_empty() {
            return Err(format!("{folder}: empty ID"));
        }
        if !id
            .bytes()
            .all(|byte| matches!(byte, b'a'..=b'z' | b'0'..=b'9' | b'-'))
        {
            return Err(format!(
                "{folder}: ID {} may use only a-z, 0-9 and -",
                id.escape_debug()
            ));
        }
        if id == NO_MODE {
            return Err(format!("{folder}: ID {NO_MODE} is reserved"));
        }
        if self.experiences.contains_key(id) || self.addons.contains_key(id) {
            return Err(format!("duplicate package ID {id}"));
        }
        Ok(id.to_owned())
    }

    /// Return the same definition used by select, including its actual project folder.
    pub(super) fn experience_definition(&self, id: &str) -> Option<(&str, &Experience)> {
        self.experiences
            .get(id)
            .map(|p| (p.folder.as_str(), &p.manifest))
    }

    pub(super) fn addon_definition(&self, id: &str) -> Option<(&str, &Addon, &[String])> {
        self.addons
            .get(id)
            .map(|p| (p.folder.as_str(), &p.manifest, p.requested.as_slice()))
    }

    /// Validates one experience. Nothing replaces a missing or unknown choice.
    pub fn select(&self, id: &str) -> Result<Selection, String> {
        let package = self
            .experiences
            .get(id)
            .ok_or_else(|| format!("unknown experience {id}"))?;
        self.resolve(package)
            .map_err(|error| format!("experience {id}: {error}"))
    }

    fn resolve(&self, package: &ExperiencePackage) -> Result<Selection, String> {
        let mode = &package.manifest.game_mode;
        let shared = &package.mode.game_mode;
        if mode.is_empty() || shared.is_empty() {
            return Err("empty game mode".into());
        }
        if mode != shared {
            return Err(format!(
                "game mode {} differs from shared profile {}",
                mode.escape_debug(),
                shared.escape_debug()
            ));
        }
        // Until modes have their own manifests, the experience of that name provides one.
        let provided = self
            .experiences
            .get(mode)
            .is_some_and(|provider| provider.manifest.game_mode == *mode);
        if mode != NO_MODE && !provided {
            return Err(format!("unknown game mode {}", mode.escape_debug()));
        }

        let declared = &package.manifest.addons;
        let (client, server) = (&package.client.addons, &package.server.addons);
        for (list, ids) in [
            ("experience", declared),
            ("client", client),
            ("server", server),
        ] {
            for (index, id) in ids.iter().enumerate() {
                if ids[..index].contains(id) {
                    return Err(format!("{list} lists addon {} twice", id.escape_debug()));
                }
            }
        }
        for id in declared {
            if !self.addons.contains_key(id) {
                return Err(format!("missing addon {}", id.escape_debug()));
            }
        }
        for (realm, ids) in [("client", client), ("server", server)] {
            if let Some(id) = ids.iter().find(|id| !declared.contains(id)) {
                return Err(format!(
                    "{realm} selects undeclared addon {}",
                    id.escape_debug()
                ));
            }
        }
        for id in declared {
            if !client.contains(id) && !server.contains(id) {
                return Err(format!("addon {id} is in neither realm"));
            }
        }
        Ok(Selection {
            experience: package.manifest.id.clone(),
            mode: (mode != NO_MODE).then(|| mode.clone()),
            client: client.clone(),
            server: server.clone(),
        })
    }

    /// Lists the package IDs, or describes one package. The embedded catalog reads
    /// `blank` from the working directory. An opened catalog answers from itself.
    pub fn describe(&self, id: Option<&str>) -> Result<String, String> {
        let Some(id) = id else {
            return Ok(self
                .experiences
                .keys()
                .chain(self.addons.keys())
                .cloned()
                .collect::<Vec<_>>()
                .join("\n"));
        };
        if id == BLANK
            && let Some(folder) = &self.blank_from
        {
            return Self::open(folder)?.describe_experience(id);
        }
        if id == BLANK || self.experiences.contains_key(id) {
            return self.describe_experience(id);
        }
        let AddonPackage {
            folder, manifest, ..
        } = self
            .addons
            .get(id)
            .ok_or_else(|| format!("unknown builtin: {id}"))?;
        Ok(format!(
            "addon {id} {} | client and server: {folder}/{}",
            manifest.version.escape_debug(),
            manifest.shared
        ))
    }

    fn describe_experience(&self, id: &str) -> Result<String, String> {
        let Selection {
            mode,
            client,
            server,
            ..
        } = self.select(id)?;
        let names = |addons: &[String]| {
            if addons.is_empty() {
                "none".to_owned()
            } else {
                addons.join(", ")
            }
        };
        let realms = if client == server {
            format!("client and server: {}", names(&client))
        } else {
            format!("client: {} | server: {}", names(&client), names(&server))
        };
        Ok(format!(
            "experience {id} {} | mode {} | {realms}",
            self.experiences[id].manifest.version.escape_debug(),
            mode.as_deref().unwrap_or(NO_MODE)
        ))
    }
}
