use std::{collections::BTreeMap, num::NonZero};

use bevy_ecs::entity::Entity;

use crate::{Epoch, Handle, HandleField, Kind, ObjectId, Owner, Realm, WorldError};

#[derive(Clone, Copy)]
pub(crate) struct Record {
    pub id: ObjectId,
    pub kind: Kind,
    pub owner: Owner,
    pub entity: Entity,
}

struct Slot {
    generation: NonZero<u32>,
    live: Option<Record>,
}

/// Maps persistent IDs and handles to Bevy entities.
pub(crate) struct Registry {
    epoch: Epoch,
    realm: Realm,
    slots: Vec<Slot>,
    free: Vec<u32>,
    by_id: BTreeMap<ObjectId, u32>,
}

impl Registry {
    pub fn new(epoch: Epoch, realm: Realm) -> Self {
        Self {
            epoch,
            realm,
            slots: Vec::new(),
            free: Vec::new(),
            by_id: BTreeMap::new(),
        }
    }

    pub fn realm(&self) -> Realm {
        self.realm
    }

    pub fn contains(&self, id: ObjectId) -> bool {
        self.by_id.contains_key(&id)
    }

    /// The caller has already refused a duplicate ID.
    pub fn insert(&mut self, record: Record) -> Handle {
        let slot = self.free.pop().unwrap_or_else(|| {
            let slot = u32::try_from(self.slots.len()).expect("Bevy runs out of entities first");
            self.slots.push(Slot {
                generation: NonZero::<u32>::MIN,
                live: None,
            });
            slot
        });
        self.slots[slot as usize].live = Some(record);
        self.by_id.insert(record.id, slot);
        self.handle(slot, &record)
    }

    pub fn resolve(&self, handle: Handle) -> Result<Record, WorldError> {
        let stale = |field| Err(WorldError::Stale(field));
        if handle.epoch != self.epoch {
            return stale(HandleField::Epoch);
        }
        if handle.realm != self.realm {
            return stale(HandleField::Realm);
        }
        let Some(slot) = self.slots.get(handle.slot as usize) else {
            return stale(HandleField::Slot);
        };
        let Some(record) = slot.live.filter(|_| slot.generation == handle.generation) else {
            return stale(HandleField::Generation);
        };
        if handle.kind != record.kind {
            return stale(HandleField::Kind);
        }
        if handle.owner != record.owner {
            return stale(HandleField::Owner);
        }
        Ok(record)
    }

    /// Frees the slot under a new generation, or retires it when none is left.
    pub fn remove(&mut self, handle: Handle) -> Result<Record, WorldError> {
        let record = self.resolve(handle)?;
        let slot = &mut self.slots[handle.slot as usize];
        slot.live = None;
        if let Some(next) = slot.generation.checked_add(1) {
            slot.generation = next;
            self.free.push(handle.slot);
        }
        self.by_id.remove(&record.id);
        Ok(record)
    }

    pub fn find(&self, id: ObjectId) -> Option<Handle> {
        let slot = *self.by_id.get(&id)?;
        let record = self.slots[slot as usize].live.as_ref()?;
        Some(self.handle(slot, record))
    }

    /// Live records in ID order.
    pub fn records(&self) -> impl Iterator<Item = &Record> {
        self.by_id
            .values()
            .filter_map(|&slot| self.slots[slot as usize].live.as_ref())
    }

    fn handle(&self, slot: u32, record: &Record) -> Handle {
        Handle {
            epoch: self.epoch,
            realm: self.realm,
            slot,
            generation: self.slots[slot as usize].generation,
            kind: record.kind,
            owner: record.owner,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn registry() -> Registry {
        Registry::new(Epoch::fresh().unwrap(), Realm::Server)
    }

    fn record(id: u64) -> Record {
        Record {
            id: ObjectId(NonZero::new(id).unwrap()),
            kind: Kind::Prop,
            owner: Owner(NonZero::<u32>::MIN),
            entity: Entity::PLACEHOLDER,
        }
    }

    #[test]
    fn w10_each_wrong_field_is_named() {
        let mut registry = registry();
        let good = registry.insert(record(1));
        assert!(registry.resolve(good).is_ok());

        let two = NonZero::new(2).unwrap();
        let wrong = [
            (
                Handle {
                    epoch: Epoch::fresh().unwrap(),
                    ..good
                },
                HandleField::Epoch,
            ),
            (
                Handle {
                    realm: Realm::Client,
                    ..good
                },
                HandleField::Realm,
            ),
            (Handle { slot: 1, ..good }, HandleField::Slot),
            (
                Handle {
                    generation: two,
                    ..good
                },
                HandleField::Generation,
            ),
            (
                Handle {
                    kind: Kind::Marker,
                    ..good
                },
                HandleField::Kind,
            ),
            (
                Handle {
                    owner: Owner(two),
                    ..good
                },
                HandleField::Owner,
            ),
        ];
        for (handle, field) in wrong {
            assert_eq!(
                registry.resolve(handle).err(),
                Some(WorldError::Stale(field))
            );
        }
        assert!(registry.resolve(good).is_ok());
    }

    #[test]
    fn w16_last_generation_retires_its_slot() {
        let mut registry = registry();
        registry.insert(record(1));
        registry.slots[0].generation = NonZero::<u32>::MAX;
        let last = registry.find(record(1).id).unwrap();
        registry.remove(last).unwrap();

        let next = registry.insert(record(2));
        assert_eq!((next.slot, next.generation.get()), (1, 1));
        assert_eq!(
            registry.resolve(last).err(),
            Some(WorldError::Stale(HandleField::Generation))
        );
    }
}
