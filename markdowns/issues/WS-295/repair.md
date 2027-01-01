# Repair

[Overview](README.md)

2027-01-01 · Applied the test-only extraction on base `eb71d7399093866ad031a41db1519c8a158bf0cc`. The [wire test module](../../../game/runtime/launch/gameplay_wire.rs) now owns the framing assertion sequence. The helper reuses the existing byte fixture, record decoder and refusal helpers. The expected magic, reserved offsets, identity offsets, status values and diagnostics are unchanged. Short cases were retained inline because extraction would add a call without meaningfully reducing duplication.

The base identities below are Git blobs at the named revision. Installed identities are SHA-256 of the edited files.

| Source | Base blob | Installed SHA-256 |
| --- | --- | --- |
| [Wire declaration and helper](../../../game/runtime/launch/gameplay_wire.rs) | `6344b7e93d583862816aff9b423a0fd13d8373e0` | `5486C79229283F03C081FB955BC77494BDBBF495A7480DA882F98E5F6867D96C` |
| [Client leaf](../../../game/runtime/launch/cases/gameplay_wire/client-wrong-magic-reserved-status-and-zero-identity-refuse.rs) | `f308a715a262082b45f94ce0920a237082b943c5` | `AD9A004A736C87F6B160C4C5E6974211CD394893FCEAD32147399A3581854F25` |
| [Server leaf](../../../game/runtime/launch/cases/gameplay_wire/server-wrong-magic-reserved-status-and-zero-identity-refuse.rs) | `f308a715a262082b45f94ce0920a237082b943c5` | `AD9A004A736C87F6B160C4C5E6974211CD394893FCEAD32147399A3581854F25` |
| [Incompatible-client leaf](../../../game/runtime/launch/cases/gameplay_wire/incompatible-client-wrong-magic-reserved-status-and-zero-identity-refuse.rs) | `f308a715a262082b45f94ce0920a237082b943c5` | `AD9A004A736C87F6B160C4C5E6974211CD394893FCEAD32147399A3581854F25` |

Each leaf still declares its own `#[test]` and calls `check_selection_records()`. The helper is inside `#[cfg(test)]`, and the existing client, server and incompatible-client includes retain their feature gates. The [suite manifest](../../../tools/tests/suites/launch-trial-rust/suite.json) and role descriptors did not change.
