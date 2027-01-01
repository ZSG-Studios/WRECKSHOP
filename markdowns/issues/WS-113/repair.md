# Repair

[Overview](README.md)

Startup & Selection supplied the missing startup and Host declarations with role and platform conditions. Server checked the declaration structure across roles before combined integration.

### Public source and patch identity

The reviewed declaration patch `0C3829E07E5D8BE586684230810004E866F1465CF308F48AA2B3BE9D0DD1EC8F` changed two files:

| Source | Reviewed before → after |
| --- | --- |
| [game/runtime/launch/mod.rs](../../../game/runtime/launch/mod.rs) | `F61F773B` → `72F16099` |
| [game/server/live/mod.rs](../../../game/server/live/mod.rs) | `C7F0DEA3` → `DAD0A272` |

The reviewed delta inserted the runtime declarations for `fixture_io_owner`, `fixture_owned`, `ordinary_full_fixture` and `ordinary_full_startup`, and the server declaration for `full_display_handoff`. These declarations connect existing modules to their intended role builds. The source table identifies the reviewed declaration-only delta. The applied result was established later by the matching compiled role receipts.
