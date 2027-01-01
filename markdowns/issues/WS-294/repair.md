# Repair

[Overview](README.md)

2027-01-01 · Core · Engine installed seven test-only changes on `eb71d739`. The existing `#[cfg(test)]` module in [gameplay_fixture.rs](../../../game/runtime/launch/gameplay_fixture.rs) now owns the shared assertion bodies. Each role's physical leaf calls the corresponding helper from its original `#[test]` function. Assertions, values, order, feature gates and registration were preserved.

| Repo-relative source | Baseline Git blob at `eb71d739` | Installed SHA-256 |
| --- | --- | --- |
| `game/runtime/launch/gameplay_fixture.rs` | `ed3258c15f79a7256dd95aa73927aea240bf8c65` | `7CD19DBB342FE2CE4C143872475517AAFDF77986563BF288009FAED1BF80119E` |
| `game/runtime/launch/cases/gameplay_fixture/{client,server,incompatible-client}-missing-refused-and-mismatched-acceptance-never-dispatch.rs` (three files) | `e194488df01ff4c07ad61779d95ae54f775f620a` each | `965FE032AAA5645AD67EE4826E1615400FD466DAB586FC9C255BF869348A9B53` each |
| `game/runtime/launch/cases/gameplay_fixture/{client,server,incompatible-client}-wrong-lead-passive-role-or-window-refuses.rs` (three files) | `3461e86806acd0942393e17fe89a3c870c3eb6a5` each | `ADC618BE840B762CA466483C039094D0BFA27B5C6DBCD7BFABC4EF5EA0E82231` each |

`assert_missing_refused_and_mismatched_acceptance_never_dispatch` preserves the missing receipt, explicit Host refusal and mismatched proposal checks. `assert_wrong_lead_passive_role_or_window_refuses` preserves the three malformed selection checks and the separate check in which both scopes agree that the passive role is false. Each helper holds a complete assertion sequence so a later update applies uniformly across roles. The other five triplets remain local to their test files, and the three server-only tests remain separate.

The [trial source checker](../../../tools/pipeline/domains/launch/trial_rust_sources.lua) and [registered suite](../../../tools/tests/suites/launch-trial-rust/suite.json) required no changes.
