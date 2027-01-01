# Repair

[Overview](README.md)

## 2027-01-01 · C24 integration

Against `eb71d7399093866ad031a41db1519c8a158bf0cc`, the two assertion groups moved into `assert_authored_receipt_results` and `assert_passive_and_missing_receipt_results` in the existing test-only module in [input.rs](../../../game/client/play/input.rs). Each physical leaf now calls its matching helper from its original `#[test] fn`. This keeps a single expectation per behavior and preserves per-role compilation and discovery.

| Public source | Base SHA-256 at eb71d739 (LF) | Installed SHA-256 |
| --- | --- | --- |
| `game/client/play/input.rs` | `61A277079EA770D583B9BE9CBCEE023EBEE150E5E97844FB50F7E320B5A61C51` | `EEE6311FD6A79DE97815F4A1C3C4FA562C0872D7724D5DAC119978C01710B2F3` |
| `game/client/play/cases/input/client/receipt_preserves_original_retry_and_unknown_results.rs` | `A15B098D1D27397F6BFCF8908EFDB69258A52BDEF6CCC59C075C37C71160E939` | `31F0B8487918C5F416CEAAC409A937594A853CF90C5BC0C4F617A97F009721F6` |
| `game/client/play/cases/input/client/receipt_distinguishes_passive_from_missing_ledger.rs` | `851F83CFFE58F451E9AB3666D5C57AF41DB33E6C5258618086413B27E33A14A9` | `105866629FE46089D82B8EF94C2D71F7FCB24F4971AF0CB8FA30FA3D5EDCB5E2` |
| `game/client/play/cases/input/incompatible-client/receipt_preserves_original_retry_and_unknown_results.rs` | `A15B098D1D27397F6BFCF8908EFDB69258A52BDEF6CCC59C075C37C71160E939` | `31F0B8487918C5F416CEAAC409A937594A853CF90C5BC0C4F617A97F009721F6` |
| `game/client/play/cases/input/incompatible-client/receipt_distinguishes_passive_from_missing_ledger.rs` | `851F83CFFE58F451E9AB3666D5C57AF41DB33E6C5258618086413B27E33A14A9` | `105866629FE46089D82B8EF94C2D71F7FCB24F4971AF0CB8FA30FA3D5EDCB5E2` |

This change has no script delta. The existing [suite manifest](../../../tools/tests/suites/launch-trial-rust/suite.json), [runner](../../../tools/pipeline/domains/launch/trial_rust.lua) and [source validator](../../../tools/pipeline/domains/launch/trial_rust_sources.lua) retain the case-to-role, exact function and physical source requirements.
