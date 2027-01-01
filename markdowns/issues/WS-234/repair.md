# Repair

[Overview](README.md)

On 2026-12-31, Client made an unwritten trial ledger and a failed clock-trace write fail their owning paths. Script-load capture now refuses a record from outside the selected input binding. The cases exercise the installed writer and capture behavior instead of filling in missing evidence.

## Applied source and case registration

| Repo-relative path | Recorded SHA-256 prefix | Change |
| --- | --- | --- |
| `game/client/mod.rs` | `75F17558` → `749BC23F` | Make the unwritten trial receipt fail the run. The first identity is the recorded composite base. |
| `game/client/play/capture.rs` | `B5B75C05` → `BE2E0F17` | Return failed clock writes to the owning capture path and refuse a script-load record from outside the selected inputs. |
| `game/client/cases/mod/an_unwritten_trial_ledger_fails_the_run.rs` | `ACB07FDD` | Cover the unwritten receipt. |
| `game/client/play/cases/capture/a_failed_clock_trace_fails_the_capture.rs` | `91483168` | Cover the failed clock write. |
| `game/client/play/cases/capture/a_foreign_script_load_is_refused.rs` | `CA26FBAD` | Cover the foreign record in the Windows case. |

The recorded closure exercises the registered cases in `tools/tests/suites/native-rust-trial-client/` and `tools/tests/suites/native-rust-client-inline/`. The Client registration handoff lists `tools/tests/expected.json` and matching source pins. Unknown: the final registration hashes attributable to this issue. The adjacent launcher edits are outside the three-case closure.
