use std::collections::{BTreeMap, BTreeSet};

use bevy_transform::components::Transform;

use crate::{Kind, ObjectId, Owner, WorldId};

/// Everything needed to rebuild a world, held in memory.
#[derive(Clone, Debug, PartialEq)]
pub struct Snapshot {
    pub world: WorldId,
    pub objects: Vec<ObjectRecord>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct ObjectRecord {
    pub id: ObjectId,
    pub kind: Kind,
    pub owner: Owner,
    pub parent: Option<ObjectId>,
    pub local: Transform,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SnapshotError {
    DuplicateId(ObjectId),
    MissingParent { child: ObjectId, parent: ObjectId },
    Cycle(ObjectId),
    InvalidTransform(ObjectId),
}

pub(crate) fn is_valid(transform: &Transform) -> bool {
    transform.is_finite() && transform.rotation.is_normalized()
}

impl Snapshot {
    /// Checks the whole snapshot. Does not depend on the order of `objects`.
    pub(crate) fn validate(&self) -> Result<(), SnapshotError> {
        let mut parents = BTreeMap::new();
        for object in &self.objects {
            if !is_valid(&object.local) {
                return Err(SnapshotError::InvalidTransform(object.id));
            }
            if parents.insert(object.id, object.parent).is_some() {
                return Err(SnapshotError::DuplicateId(object.id));
            }
        }

        // IDs whose ancestors are already known to end at a root.
        let mut settled = BTreeSet::new();
        for &start in parents.keys() {
            let mut path = BTreeSet::new();
            let mut next = Some((start, start));
            while let Some((child, id)) = next {
                if settled.contains(&id) {
                    break;
                }
                let Some(&parent) = parents.get(&id) else {
                    return Err(SnapshotError::MissingParent { child, parent: id });
                };
                if !path.insert(id) {
                    return Err(SnapshotError::Cycle(id));
                }
                next = parent.map(|parent| (id, parent));
            }
            settled.append(&mut path);
        }
        Ok(())
    }
}
