# Repair

[Overview](README.md)

On 2026-12-29 Test Infrastructure added exactly six required entries. The sources were ordinary Full server, display handoff, owned fixture, ordinary Full fixture, fixture I/O owner and runtime startup. The initial inventory grew from 166 to 172 files.

### Public source and patch identity

The historical TI81 Files-only delta `45588FC3` changed the inventory from `B12B7CD6` to `DB5F4E68`. The integrated portable registration was verified against `4DD92F7E` in [tools/tests/expected.json](../../../tools/tests/expected.json). The exact six inserted entries were:

- `game/server/live/ordinary_full.rs`
- `game/server/live/full_display_handoff.rs`
- `game/runtime/launch/fixture_owned.rs`
- `game/runtime/launch/ordinary_full_fixture.rs`
- `game/runtime/launch/fixture_io_owner.rs`
- `game/runtime/launch/ordinary_full_startup.rs`

The additions make the six existing source dependencies visible to layout validation. Each was present exactly once in the passing portable selection. The fixing commit is **Unknown**.
