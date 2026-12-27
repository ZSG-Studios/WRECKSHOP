use std::{
    fmt,
    num::NonZero,
    sync::atomic::{AtomicU32, Ordering},
};

/// Names a world across restarts.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct WorldId(pub NonZero<u64>);

/// Names an object across restarts. Snapshots use this, never a [`Handle`].
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct ObjectId(pub NonZero<u64>);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Owner(pub NonZero<u32>);

impl fmt::Display for ObjectId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        self.0.fmt(f)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Realm {
    Client,
    Server,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Prop,
    Marker,
}

/// One lifetime of a world in this process. Never saved and never repeated.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Epoch(NonZero<u32>);

impl Epoch {
    /// Returns `None` once every value is used, so an old epoch cannot return.
    pub(crate) fn fresh() -> Option<Self> {
        static LAST: AtomicU32 = AtomicU32::new(0);
        let last = LAST
            .try_update(Ordering::Relaxed, Ordering::Relaxed, |last| {
                last.checked_add(1)
            })
            .ok()?;
        NonZero::new(last + 1).map(Self)
    }
}

/// Refers to one live object. It stops working when the object is destroyed or
/// its world is restored, even if the slot is used again.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Handle {
    pub(crate) epoch: Epoch,
    pub(crate) realm: Realm,
    pub(crate) slot: u32,
    pub(crate) generation: NonZero<u32>,
    pub(crate) kind: Kind,
    pub(crate) owner: Owner,
}

impl Handle {
    pub fn slot(&self) -> u32 {
        self.slot
    }

    pub fn generation(&self) -> NonZero<u32> {
        self.generation
    }
}

/// The first part of a refused handle that did not match.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HandleField {
    Epoch,
    Realm,
    Slot,
    Generation,
    Kind,
    Owner,
}
