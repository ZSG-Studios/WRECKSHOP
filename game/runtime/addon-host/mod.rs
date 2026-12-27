//! Checked-in definitions only. Selecting a package never starts a guest or a session.
use crate::shared::{
    addons::{Addon, ModuleProfile},
    experiences::{Experience, RealmProfile},
    gamemodes::GameMode,
    schemas::parse,
};
use std::collections::BTreeMap;

pub struct Catalog {
    addons: BTreeMap<String, Addon>,
    experience: Experience,
    mode: GameMode,
    client: RealmProfile,
    server: RealmProfile,
}

macro_rules! definition {
    ($folder:expr, $file:literal) => {
        parse(
            concat!($folder, "/", $file),
            include_str!(concat!(
                env!("CARGO_MANIFEST_DIR"),
                "/../",
                $folder,
                "/",
                $file
            )),
        )?
    };
}

fn movement_addon(
    language: &str,
    addon: Addon,
    client: ModuleProfile,
    server: ModuleProfile,
) -> Result<Addon, String> {
    if addon.id != format!("movement-{language}")
        || addon.language != language
        || addon.shared != "shared/src"
        || addon.client != "client/profile.toml"
        || addon.server != "server/profile.toml"
        || client.realm != "client"
        || server.realm != "server"
        || client.module != addon.shared
        || server.module != addon.shared
    {
        return Err(format!("inconsistent movement package for {language}"));
    }
    Ok(addon)
}

impl Catalog {
    pub fn builtin() -> Result<Self, String> {
        // Embed the same language IDs as tools/addons/catalog.psd1.
        macro_rules! movement {
            ($($language:literal),+) => {
                [$(movement_addon(
                    $language,
                    definition!(concat!("addons/", $language, "/movement"), "addon.toml"),
                    definition!(concat!("addons/", $language, "/movement"), "client/profile.toml"),
                    definition!(concat!("addons/", $language, "/movement"), "server/profile.toml"),
                )?),+]
            };
        }
        let addons: BTreeMap<_, _> = movement!(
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
        )
        .into_iter()
        .map(|addon| (addon.id.clone(), addon))
        .collect();

        let experience: Experience = definition!("experiences/movement", "experience.toml");
        let mode: GameMode = definition!("experiences/movement", "shared/profile.toml");
        let client: RealmProfile = definition!("experiences/movement", "client/profile.toml");
        let server: RealmProfile = definition!("experiences/movement", "server/profile.toml");
        let catalog = Self {
            addons,
            experience,
            mode,
            client,
            server,
        };
        catalog.validate_selection()?;
        Ok(catalog)
    }

    fn validate_selection(&self) -> Result<(), String> {
        let selected = &self.experience.addons;
        if self.experience.id != "movement"
            || self.mode.game_mode != self.experience.game_mode
            || self.client.realm != "client"
            || self.server.realm != "server"
            || selected.is_empty()
        {
            return Err("inconsistent movement experience".into());
        }
        for profile in [&self.client, &self.server] {
            for id in &profile.addons {
                if !selected.contains(id) {
                    return Err(format!(
                        "{} references undeclared addon {id}",
                        profile.realm
                    ));
                }
            }
        }
        for id in selected {
            if !self.addons.contains_key(id) {
                return Err(format!("missing addon {id}"));
            }
            if !self.client.addons.contains(id) && !self.server.addons.contains(id) {
                return Err(format!("addon {id} is missing from both realms"));
            }
        }
        Ok(())
    }

    pub fn describe(&self, id: Option<&str>) -> Result<String, String> {
        let experience = &self.experience;
        let Some(id) = id else {
            return Ok(std::iter::once(&experience.id)
                .chain(self.addons.keys())
                .cloned()
                .collect::<Vec<_>>()
                .join("\n"));
        };
        if id == experience.id {
            let names = |profile: &RealmProfile| {
                if profile.addons.is_empty() {
                    "none".to_owned()
                } else {
                    profile.addons.join(", ")
                }
            };
            let realms = if self.client.addons == self.server.addons {
                format!("client and server: {}", names(&self.client))
            } else {
                format!(
                    "client: {} | server: {}",
                    names(&self.client),
                    names(&self.server)
                )
            };
            return Ok(format!(
                "experience {id} {} | mode {} | {realms}",
                experience.version, self.mode.game_mode
            ));
        }
        let addon = self
            .addons
            .get(id)
            .ok_or_else(|| format!("unknown builtin: {id}"))?;
        Ok(format!(
            "addon {id} {} | client and server: addons/{}/movement/{}",
            addon.version, addon.language, addon.shared
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn distinct_realms_cover_only_declared_and_available_addons() {
        let mut catalog = Catalog::builtin().unwrap();
        catalog.server.addons = vec!["movement-c".into()];
        assert!(catalog.validate_selection().is_err());

        catalog.experience.addons.push("movement-c".into());
        catalog.validate_selection().unwrap();
        assert_eq!(
            catalog.describe(Some("movement")).unwrap(),
            "experience movement 0.1.0 | mode movement | client: movement-rust | server: movement-c"
        );

        catalog.client.addons.clear();
        assert!(catalog.validate_selection().is_err());
        catalog.client.addons.push("movement-rust".into());
        catalog.addons.remove("movement-c");
        assert!(catalog.validate_selection().is_err());
    }

    #[test]
    fn movement_resolves_both_realms_and_all_language_variants() {
        let catalog = Catalog::builtin().unwrap();
        assert_eq!(catalog.addons.len(), 11);
        assert_eq!(catalog.describe(None).unwrap().lines().count(), 12);
        for id in catalog.addons.keys() {
            assert!(catalog.describe(Some(id)).unwrap().contains(id));
        }
        assert_eq!(
            catalog.describe(Some("movement")).unwrap(),
            "experience movement 0.1.0 | mode movement | client and server: movement-rust"
        );
        assert!(catalog.describe(Some("movement-unknown")).is_err());
    }
}
