# Repair

[Overview](README.md)

2026-12-31 — The module selection path gained validation of the export file type before accepting the selected path. The new refusal applied to linked exports in the reviewed Windows case.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `game/runtime/selection.rs` (`read_module`) | Applied export validation refuses an invalid file type or linked export before accepting the module. | Networking accepted `EA4BCCFC`. The pre-repair file identity is Unknown. |
| `game/runtime/cases/selection/a_linked_export_is_refused.rs` and `tools/tests/suites/native-rust-client-inline/cases/a-linked-export-is-refused.json` | Windows regression and registration for the linked export refusal. | Reviewed original Rust case `D83BA757`. The check-to-open interval and hard links remain outside this proof. |
