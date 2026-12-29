//! Public identity of the resolved movement project, independent of its installation root.
use super::TICK_HZ;
use crate::runtime::selection::Project;
use bevy::prelude::*;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

// Bump when the gameplay wire contract changes, independently of the guest ABI.
const PROJECT_SCHEMA: u32 = 1;
// The negative build uses the same digest recipe and announcement as the normal pair.
const SCHEMA: u32 = if cfg!(feature = "test-incompatible-client") {
    PROJECT_SCHEMA + 1
} else {
    PROJECT_SCHEMA
};

#[derive(Resource, Clone, Copy, Debug, Eq, PartialEq)]
pub struct ProjectVersion {
    pub schema: u32,
    pub digest: [u8; 32],
}

impl ProjectVersion {
    /// Hash the seven definitions in selection::resolve_in order. The final
    /// input names the Wasm already read by the resolver. Use that exact image.
    pub fn from_project(project: &Project) -> Result<Self, String> {
        Self::with_schema(project, SCHEMA)
    }

    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    pub(crate) fn from_gameplay(
        project: &Project,
        selected: &crate::shared::trial::TrialApplication,
    ) -> Result<Self, String> {
        Self::with_schema(project, selected.schema())
    }

    fn with_schema(project: &Project, schema: u32) -> Result<Self, String> {
        let module = project.module.as_ref().ok_or("missing movement module")?;
        let Some((export, definitions)) = project.inputs.split_last() else {
            return Err("missing movement project inputs".into());
        };
        if definitions.len() != 7 || export != &module.path {
            return Err("incomplete movement project input list".into());
        }

        let mut hash = Sha256::new();
        hash.update(b"wreckshop.movement\0");
        hash.update(schema.to_le_bytes());
        hash.update(TICK_HZ.to_le_bytes());
        field(&mut hash, project.selection.experience.as_bytes());
        for (index, definition) in definitions.iter().enumerate() {
            let bytes = std::fs::read(definition)
                .map_err(|error| format!("movement definition {}: {error}", index + 1))?;
            field(&mut hash, &bytes);
        }
        field(&mut hash, module.id.as_bytes());
        field(&mut hash, module.version.as_bytes());
        hash.update(module.digest);
        Ok(Self {
            schema,
            digest: hash.finalize().into(),
        })
    }
}

fn field(hash: &mut Sha256, bytes: &[u8]) {
    hash.update((bytes.len() as u64).to_le_bytes());
    hash.update(bytes);
}

/// The wire carries only the client's declaration. Peer identity stays local.
#[derive(Clone, Copy, Serialize, Deserialize)]
pub(super) struct Announcement {
    pub schema: u32,
    pub digest: [u8; 32],
}

/// Observed declaration for the server session owner. No decision is implied.
#[derive(Message, Clone, Copy, Debug)]
pub struct ReceivedVersion {
    pub peer: Entity,
    pub schema: u32,
    pub digest: [u8; 32],
}
