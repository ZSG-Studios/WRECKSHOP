# Repair

[Overview](README.md)

2026-12-31. Server corrected reliable action ordering so that a newer Move does not make a delayed Take or Release stale. It also fixed the separate dispatch path that could drop a reliable action before authority applied it. Repeated actions still have no second effect.

## Applied files and references

- `game/server/authority/mod.rs` reviewed identity `ED55DEBE` is the applied reliable-action ordering correction. `game/server/authority/edges.rs` reviewed identity `C5AFA4A0` is the applied follow-up preserving dispatch of reliable actions. The reason for both changes was to let a valid delayed Take or Release take effect exactly once after a Move.
- The source review also identified `game/server/authority/tests.rs` at `9BE5202A` and the separate reliable-action survival case at `6FD6BFBD`. No separate command script change was cited. Exact pre-edit digests and a standalone repair commit are Unknown in the closure record.
