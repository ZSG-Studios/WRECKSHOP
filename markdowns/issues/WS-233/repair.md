# Repair

[Overview](README.md)

On 2026-12-31, Rendering & UI implemented a shared ledger for the timing-row producers. A reached-window writer keeps the existing table names. If the app exits early, the shutdown guard writes the retained rows with an incomplete marker. An in-progress write is drained, and the seven table writes are independent.

## Applied source and case registration

| Repo-relative path | Recorded repaired bytes | Change |
| --- | --- | --- |
| `game/client/rendering/frame_probe.rs` | `A89E839F` | Retain partial rows through orderly shutdown, keep normal names after a completed window and let later table writes proceed after an individual write failure. |
| `game/client/rendering/cases/frame_probe/early_exit_keeps_partial_rows_marked_incomplete.rs` | `84703DE5` | Require incomplete output on early exit. |
| `game/client/rendering/cases/frame_probe/reached_window_keeps_full_table_names.rs` | `4486B519` | Require normal names after a completed window. |

The hashes identify the recorded reviewed sources. The two passing selectors were registered under `tools/tests/suites/native-rust-client-inline/`, in `suite.json` and the corresponding case JSON files. The registration plan also lists `tools/tests/expected.json` and `tools/tests/suites/build-consumers/consumers.json`. Unknown: the original probe preimage and closing hashes for the registration files.
