# Repair

[Overview](README.md)

2026-12-31 — The reported mismatch sat at both authority installation and protocol approval. The reviewed trial Host case registers a Zero trial Host before invoking the same installation path used by the authority.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `game/server/authority/mod.rs` (`install`, `ProtocolApproval::compare`) | Uses the selected trial schema consistently during authority installation and protocol comparison. This is the applied repair. | Pre-repair and applied file digests are Unknown. |
| `game/server/authority/cases/trial_observer_tests/trial_host_installs_its_own_schema.rs` and `tools/tests/suites/native-rust-trial-server/cases/trial-host-installs-its-own-schema.json` | Rust regression and registered selector. The trial Host accepts the trial schema and rejects the ordinary or mixed schema. | Recorded source `D4F5F1948196D67DEC1E75771B4DC82E113B4079A85E557A3A4520FFDA5D7F86`, descriptor `7A1FBA7C8B0A491BD00916A35C27F667D68BDAD516B4790F40EF604E6AAAB580`. |
