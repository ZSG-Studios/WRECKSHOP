# WRECKSHOP validation

Apply the [repair batch rule](../../markdowns/team.md#repair-batch-rule) before any test. Examples do not grant execution authority.

Start with [project rules](../../AGENTS.md) and the assigned acceptance case. Verify local main with `git rev-parse --show-toplevel`, `git status -sb` and `git rev-parse HEAD`. Record relevant uncommitted inputs. Freeze expected cases, observations and a negative control before discovery. Derive expectations from the contract independently of the implementation.

## Select evidence for the combined batch

Use the [command table](tooling.md#choose-the-smallest-relevant-command)
and [task definitions](../../xmake.lua). Select the affected cases once,
including consumers of moved paths. Bind each expected result to its
inputs, revision, target, role and evidence layer. Respect the
[live input freeze](../team.md#live-test-turnaround).

For example, the [comparator suite](../../tools/tests/multiplayer/compare-cases.ps1) expects 25 authority and 44 recipient samples in the positive trace. Its wrong-tick control decrements one tick and must produce `b-entry/B:1 confirmed tick or process mismatch`. Check the exit status and every expected case. This tests synthetic traces only. A live multiplayer claim still requires observations from the actual server and clients.

Apply the owning runner's freshness rules. Reuse a matching receipt only after checking revision, dirty inputs, pins, configuration, artifact and fixture hashes, target, role and evidence layer. Share one warm build and let Cargo determine freshness. Follow [capacity rules](../../markdowns/team.md#build-capacity-and-acceptance). Run disjoint checks together only within a released batch. While an actual conflict remains, prepare expected results or inspect the prior failure. Reserve quiet time for the named performance measurement.

If only an offline reader or checker is corrected, plan a batch replay of the retained closed inputs after verifying their identities. Refresh that checker and its dependent verdicts; recollect product observations only if the original inputs are missing, mismatched or insufficient. A corrected reader does not turn a failed live run into a pass. Retain both outcomes and the exact observed scope.

## Recover and verify

Start the [repair clock](../../markdowns/team.md#two-minute-repair-loop) at first failure. Separate time to apply the fix from time to verify it. For a deadline miss, measure the slow operation on equivalent inputs before spending another full run. Keep the original live deadline and require live proof when only that run can settle the defect.

Normalize recorded timestamps with explicit offsets to UTC before subtracting.
Bind the verdict to the original terminal receipt. Treat future or offset-free
timestamps as missing evidence. Keep a preflight refusal with zero invocations
separate from an executed failure.

1. Preserve the failing receipt. Locate the first failing prerequisite or case in the matching log. Compare the expected observation with the actual value and exit status. Separate missing inputs, build failures, runner errors and product defects.
2. Repair the cause within ownership. Check WRECKSHOP integration before investigating upstream. Leave sensitive assessment and project security holds to Daybreak. Continue independent source repairs.
3. Queue the prerequisite and focused regression for the next eligible batch. For a product change, repeat the original failing product path on the corrected inputs; for a checker-only change, use the retained-input replay above. Refresh affected dependent checks. Keep the initial failure visible and stop retrying if nothing relevant changed.
4. Count expected, selected, executed and passing cases separately. Fail missing or duplicate cases. Keep blocked or skipped obligations open. Report only observed layers and identify remaining live or release checks.

When the project requires a durable regression, verify that the normal selector includes the exact case once and that its fixture and independent expectations work without `.data`. Keep disposable reproducers as evidence while the registered case is pending.

For typed PowerShell evidence, check the original value’s type before equality
or conversion. Include a one-element array containing the valid scalar when
testing scalar-only fields carried from early observations into a final record.

At the first multiplayer failure, name the unresolved behavior and isolate that step's success, failure and cleanup paths with its owner. Use the smallest existing offline reproducer before repeating the whole session. If the failure only reproduces live, instrument the next required run. Keep final live acceptance unchanged. Report time to the earliest failed step, measured failing-phase time and cleanup separately. Count only observed duplicate runs removed.

Follow [run history](../../markdowns/organization.md#run-history) for disposable logs, scratch and JSON. For acceptance, the lead records the command, identities, results, diagnostics and gaps under `markdowns/plan/results/<check-id>.md` with independent review per the [evidence rules](../../markdowns/plan/acceptance.md#evidence-rules).
