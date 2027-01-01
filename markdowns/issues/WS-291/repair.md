# Repair

[Overview](README.md)

2027-01-01 · Applied the C27 consolidation directly on `eb71d7399093866ad031a41db1519c8a158bf0cc`. Separate wrapper functions retain role-specific receipt provenance. Centralizing the assertions keeps the mutual exclusion between the two message types consistent across roles without merging their execution.

| Repository-relative path or exact path set | Before SHA-256 | Installed SHA-256 |
| --- | --- | --- |
| `game/shared/networking/gameplay.rs` | `A95D210D849A3D42D7577F709981AC2AE398F7C303B6E4D121E1660BED7381C9` | `68D35E05F99EEBD37FB3424253C131FC8C96B93741A9B4AE538D3FD5171ED070` |
| `game/shared/networking/cases/gameplay/{client,incompatible-client,server}/both_roles_register_the_selected_type.rs` | `9D15FDC21CFBB75A42B3B590656DCB8335406903A45B64479BFA021BEC543CC0` | `8D3F99687B4F779BEB6BE9EB31F1A7C188D659DD18938FE16437D1DE4639B85D` |
| `game/shared/networking/cases/gameplay/{client,incompatible-client,server}/ordinary_registration_stays_separate.rs` | `4B87C74CA49EFB9D0F0E48FAC0C7E2B0A892730EA2087014C44E2FDD6E50E068` | `CB82ABEC35CA0D29DB22CD6213E528043F216C08E1C95277218B8A702F641A6D` |

In the parent `#[cfg(test)]` module, `assert_selected_registration` retains the original `GameplayInput` positive and `InputIntent` negative; `assert_ordinary_registration` retains the inverse checks. In each leaf only the body changes, to `assert_selected_registration();` or `assert_ordinary_registration();` as appropriate. The manifest at `tools/tests/suites/launch-trial-rust/suite.json` and its six case descriptors required no change.
