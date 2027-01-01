# WRECKSHOP validation

Apply the [repair batch rule](../../markdowns/team.md#repair-batch-rule) before any test. Examples do not grant execution authority.

Start with [project rules](../../AGENTS.md) and the assigned acceptance case. Verify local main with `git rev-parse --show-toplevel`, `git status -sb` and `git rev-parse HEAD`. Record relevant uncommitted inputs. Freeze expected cases, observations and a negative control before discovery. Derive expectations from the contract independently of the implementation.

## Select evidence for the combined batch

Start from the [suite and case map](../testing.md). Match the failing
identifier to its manifest, source and original inputs. A focused result
covers only the selected case. Keep the independently expected suite,
role and live checks open until their own evidence is available.

Use the [command table](tooling.md#choose-the-smallest-relevant-command)
and [task definitions](../../xmake.lua). Select the affected cases once,
including consumers of moved paths. Bind each expected result to its
inputs, revision, target, role and evidence layer. Respect the
[live input freeze](../team.md#live-test-turnaround).

For example, the [comparator suite](../../tools/tests/suites/gameplay-compare/suite.json)
expects 25 authority and 44 recipient samples in the positive trace. Its
[wrong-recipient-tick control](../../tools/tests/suites/gameplay-compare/cases/wrong-recipient-tick.json)
changes one tick and must produce `b-entry/B:1 confirmed tick or process mismatch`.
Check the exit status and every expected case. This tests synthetic traces
only. A live multiplayer claim still requires observations from the actual
server and clients.

For supervised scripted execution, retain the actual prestart image and script
checks and the digest of the original client's script parse buffer. A staged
digest establishes input custody. A prestart image check identifies the checked
file. Join the launcher checks and client observation to the sealed terminal
result by attempt, original role, process ID and capture. Verify the worker's
load and actual application separately. Keep missing proof open and preserve
earlier verified results and failed prefixes.

Apply the owning runner's freshness rules. Reuse a matching receipt only
after checking revision, dirty inputs, pins, configuration, artifact and
fixture hashes, target, role and evidence layer. Share compatible builds
and verify [Cargo freshness](tooling.md#cargo-freshness).
Follow [capacity rules](../../markdowns/team.md#build-capacity-and-acceptance).
Run disjoint checks together only within a released batch. While an actual
conflict remains, prepare expected results or inspect the prior failure.
Reserve quiet time for the named performance measurement.

If only an offline reader or checker is corrected, plan a batch replay of the retained closed inputs after verifying their identities. Refresh that checker and its dependent verdicts; recollect product observations only if the original inputs are missing, mismatched or insufficient. A corrected reader does not turn a failed live run into a pass. Retain both outcomes and the exact observed scope.

## Recover and verify

Start the [repair clock](../../markdowns/team.md#two-minute-repair-loop) at first failure. Separate time to apply the fix from time to verify it. For a deadline miss, measure the slow operation on equivalent inputs before spending another full run. Keep the original live deadline and require live proof when only that run can settle the defect.

Normalize recorded timestamps with explicit offsets to UTC before subtracting.
Bind the verdict to the original terminal receipt. Treat future or offset-free
timestamps as missing evidence. Keep a preflight refusal with zero invocations
separate from an executed failure.

1. Preserve the receipt. Compare expected and observed behavior and exit
   status at the first failing step. Match original stdout, stderr, terminal
   status and any frame or tick evidence by attempt, role and clock. Treat
   unexamined intervals as unknown. Separate missing inputs, build, runner,
   product, cleanup and wrapper failures. A zero outer exit cannot override
   a failed child or an inconsistent receipt.
2. Repair the cause within ownership. Check WRECKSHOP integration before investigating upstream. Leave sensitive assessment and project security holds to Daybreak. Continue independent source repairs.
3. Queue the prerequisite and focused regression for the next eligible batch. For a product change, repeat the original failing product path on the corrected inputs; for a checker-only change, use the retained-input replay above. Refresh affected dependent checks. Keep the initial failure visible and stop retrying if nothing relevant changed.
4. Count expected, selected, executed and passing cases separately. Fail missing or duplicate cases. Keep blocked or skipped obligations open. Report only observed layers and identify remaining live or release checks.

When the project requires a durable regression, verify that the normal selector includes the exact case once and that its fixture and independent expectations work without `.data`. Keep disposable reproducers as evidence while the registered case is pending.

For JSON and retained legacy evidence, check the original value’s type before equality
or conversion. Include a one-element array containing the valid scalar when
testing scalar-only fields carried from early observations into a final record.

For multiplayer failures follow [live test turnaround](../team.md#live-test-turnaround).
Use the smallest existing offline reproducer before repeating a session.
Count only observed duplicate runs removed.

For a representative [invocation check](../team.md#invocation-check), use
a two-command assignment. Preserve the first result. Before the second
command, check each refusal separately. A failed or unverified required
producer, withdrawal of this command during setup or a later user pause
covering the command must each leave it unstarted. Confirm the command
remains eligible after an unrelated failure, an unrelated register change
or a nonconflicting peer start, provided its release and inputs still match.
Follow the [verification order](../team.md#verification-order). These
examples grant no execution authority.

Follow [run history](../../markdowns/organization.md#run-history) for disposable logs, scratch and JSON. For acceptance, the lead records the command, identities, results, diagnostics and gaps under `markdowns/plan/results/<check-id>.md` with independent review per the [evidence rules](../../markdowns/plan/acceptance.md#evidence-rules).

## Daily issue archive verification

Review the canonical closed issue overview and its repair, review and verification pages before admitting the four public files. Compare the verified closure date with the explicit archive date. When a historical closure date is Unknown, check the first admission date against the actual UTC day. A reopened overview keeps its earlier archive dates and original evidence. Its current files are ineligible while open.

Use the [MAIN bridge archive workflow](../../tools/workflow/main/README.md#daily-issue-archives) for the offline build route and exact issue commands. After an authorized write, check the archive inventory and member bytes, confirm repeats preserve custody, then verify the derived register against the folders and archive links. Preserve existing finished-day bytes. Hand back any mismatch with the exact day, issue ID and member so MAIN can resolve it without assigning an alternative date.
