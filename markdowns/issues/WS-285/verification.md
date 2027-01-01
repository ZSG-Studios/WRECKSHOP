# Verification

[Overview](README.md)

## 2027-01-01 — Prepared proof

The observed two-file diff passed the whitespace readback. The parse intake includes these exact installed Lua files along with three parallel cleanup files. Its unchanged parser controls are malformed syntax refusal, compilation without executing the body, and unbalanced block refusal. The preparation supplied no parser terminal, case receipt, or runtime result.

After independent review and MAIN’s exact release:

1. Run the approved Lua syntax-only check against the final pinned inputs. Retain the parser controls, exact file count, zero parse failures, signed terminal and streams.
2. Exercise the public offline `target`, `abi`, `world` and `startup blank` aliases with matching required inputs. Confirm each resolves to its registered scope and retains its expected case and terminal receipts. [The registry](../../../tools/pipeline/core/commands.lua#L194) is the routing reference. The two `build-linux-cpu` selector obligations remain deferred pending a separately authorized Linux run.
3. Run public `stale` on the eligible primary workspace and verify the native helper and the resulting subject-state output. Use the focused [upstream-check-staleness](../../../tools/tests/suites/build-run-history/cases/upstream-check-staleness.json) case for the isolated native rule when that evidence is needed. It does not cover the public call.
4. Run public `run-history` to cover the [11 registered history cases](../../../tools/tests/suites/build-run-history/suite.json). Verify exact case membership, signed terminal, streams and completion. The history commands require the primary offline native helper and its shared build reservation.

Keep the issue open until the matching results and independent checkoff are recorded. Stage One live acceptance lies outside this proof.
