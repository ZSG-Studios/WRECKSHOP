//! Compatibility entry for trusted stock GLB authoring tools.

#[path = "../../../game/client/foundry_import/mod.rs"]
mod implementation;

pub use implementation::{Inventory, Request, poll, request};
