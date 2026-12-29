//! Explicit trusted-local ordinary Host display metadata. Never authenticates a player.
#![cfg(all(windows, feature = "server"))]

use crate::server::sessions::profiles::{RequestedDisplayName, RequestedProfiles};
use serde::Deserialize;
use std::{
    collections::BTreeMap,
    fs::{self, File},
    io::Read,
    os::windows::fs::MetadataExt,
    path::{Component, Path, Prefix},
};

const MAX_BYTES: u64 = 65_536;
const MAX_PROFILES: usize = 256;
const REFUSED: &str = "requested profiles input refused";

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "PascalCase")]
struct Document {
    schema_version: u32,
    profiles: Vec<Profile>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "PascalCase")]
struct Profile {
    player_id: u64,
    requested_display_name: String,
}

/// Load only the path explicitly selected by the ordinary Host caller.
/// Supplied IDs are lookup keys for post-admission display metadata, not authority.
pub(crate) fn load(path: &Path) -> Result<RequestedProfiles, String> {
    read(path).map_err(|()| REFUSED.to_owned())
}

fn read(path: &Path) -> Result<RequestedProfiles, ()> {
    let local_disk = matches!(path.components().next(), Some(Component::Prefix(prefix))
        if matches!(prefix.kind(), Prefix::Disk(_) | Prefix::VerbatimDisk(_)));
    if !local_disk || !path.is_absolute()
        || path.components().any(|part| match part {
            Component::ParentDir => true,
            Component::Normal(name) => name.to_string_lossy().contains(':'),
            _ => false,
        })
    {
        return Err(());
    }
    for part in path.ancestors() {
        let metadata = fs::symlink_metadata(part).map_err(|_| ())?;
        if metadata.file_type().is_symlink() || metadata.file_attributes() & 0x400 != 0 {
            return Err(());
        }
    }
    let file = File::open(path).map_err(|_| ())?;
    let metadata = file.metadata().map_err(|_| ())?;
    if !metadata.is_file() || metadata.len() == 0 || metadata.len() > MAX_BYTES {
        return Err(());
    }
    let mut bytes = Vec::new();
    file.take(MAX_BYTES + 1).read_to_end(&mut bytes).map_err(|_| ())?;
    if bytes.is_empty() || bytes.len() as u64 > MAX_BYTES {
        return Err(());
    }
    let document: Document = serde_json::from_slice(&bytes).map_err(|_| ())?;
    if document.schema_version != 1
        || document.profiles.is_empty()
        || document.profiles.len() > MAX_PROFILES
    {
        return Err(());
    }
    let mut profiles = BTreeMap::new();
    for profile in document.profiles {
        let name = profile.requested_display_name;
        if profile.player_id == 0
            || name.is_empty()
            || name.len() > 256
            || name.chars().any(char::is_control)
            || profiles.insert(profile.player_id, RequestedDisplayName(name)).is_some()
        {
            return Err(());
        }
    }
    Ok(RequestedProfiles(profiles))
}
