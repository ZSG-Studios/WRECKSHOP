//! An in-memory object hierarchy with persistent IDs and checked handles.
//!
//! Bevy stores the hierarchy and propagates transforms. `App`, `World` and
//! `Entity` stay private, so every change goes through a checked operation.
//!
//! This is a trusted host crate, so its API uses Bevy's `Transform`,
//! `GlobalTransform` and `TaskPool`. The creator API is separate and exposes no
//! Bevy types.
#![forbid(unsafe_code)]

mod identity;
mod jobs;
mod registry;
mod report;
mod snapshot;
mod world;

pub use identity::{Epoch, Handle, HandleField, Kind, ObjectId, Owner, Realm, WorldId};
pub use jobs::{run_jobs, start_compute_workers};
pub use report::{Difference, first_difference};
pub use snapshot::{ObjectRecord, Snapshot, SnapshotError};
pub use world::{ObjectSpec, ObjectWorld, WorldError, WorldEvent};
