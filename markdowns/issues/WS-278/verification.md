# Verification

[Overview](README.md)

2027-01-01 · Static source and test declarations are available. Aggregate and real-tracker runtime results are unknown.

After the exact workflow build and test release:

1. Bind the four installed revisions, issue page parser and exact test sources. Run the existing issue-repair, issue-desk, issue-context and index tests as one ordinary aggregate with original terminals and full case outcomes.
2. Verify that ready and release accept canonical operational pointers and reject issue prose, wrong phase pointers and invalid receipt identity. Confirm checkout, send and handback retain only their required operational fields.
3. Change a tracked issue detail in the test fixture and prove that refresh cannot leave a stale claim usable. Exercise both explicit and inferred IDs, including disagreement, missing or closed issues and changed canonical detail.
4. Verify that a synthetic legacy fixture still works in its explicit test context, while an incomplete or malformed real tracker cannot fall back to fixture ownership or messaging.
5. On the real canonical tracker, generate the index and run the issue checker against the same source snapshot. Match one folder per ID, every required page, exact open state and stage counts, closed ID links, and the byte identity of the installed derived index. Preserve source pins, original exits and handback.

Closure requires matching passing aggregate evidence and real tracker readback. No workflow command ran as part of this intake.

## Aggregate R1 · 2027-01-01

The released repository-relative command was `xmake ws -P tools/workflow/main --offline test`. The Windows invocation used the absolute spelling of the same package path. The reviewed 49-file R1 input list is identified by SHA-256 F799C7C807C01CEA3516ECE4C47462DB28E71D16ADF6E3525F6DC82EFB692581. Relevant pinned source prefixes were Cargo.lock 9BE70A0B, issue_pages.rs 10C7B196, desk.rs EEF94767, repair.rs 96D5D649, rpc.rs 4AEE56D5 and workspace.rs 51F6805B.

The original Cargo operation D4BD7E20 returned 101. Stdout E0A1B6BD and stderr 8E2E6F36 record 56 passed and 3 failed. The enclosing command exited -1 with streams drained.

| Target | Failing test | Observed boundary |
| --- | --- | --- |
| [issue_execution.rs](../../../tools/workflow/main/tests/issue_execution.rs) | canonical_issue_executes_failure_then_recovery_before_matched_pass_and_release | The synthetic issue failed canonical validation with an empty or unexpected History section before the intended lifecycle sequence. |
| [issue_pages.rs](../../../tools/workflow/main/tests/issue_pages.rs) | claims_and_planning_bind_each_support_file_without_cross_issue_drift | A free-form request was refused because canonical issue operations require a document pointer or operational reference. The test did not reach the intended revision and claim checks. |
| [selector_set.rs](../../../tools/workflow/main/tests/selector_set.rs) | literal_selector_set_requires_exact_order_and_groups_each_member | The structured maximum selector ID set reached the free-form 4,096-byte message limit. The ordered selector assertion was unproved. |

Review the fixtures against the canonical History and pointer rules, and keep structured selector handling distinct from prose validation. Require all aggregate cases to pass on the exact corrected inputs, then run separately released real-tracker generation and archive checks. No derived index or archive acceptance follows from R1.

## Aggregate R2 · 2027-01-01

R2 terminal EF5E963D and postflight 09066AF6 match original stdout 290B92D0. The Windows workflow package aggregate completed at 14:12:18 UTC, signed outer -1 and drained. **58 passed, 1 failed**. The only failed assertion was canonical_issue_executes_failure_then_recovery_before_matched_pass_and_release at [issue_execution.rs:159](../../../tools/workflow/main/tests/issue_execution.rs#L159), actual null and expected true from the issue response. Preserve R1 and R2 separately. Require a clean aggregate after corrective source handback, including the unchanged assertion, both open and closed responses, and archive dates and rollover.

## Public Xmake invocation packet

Inactive until MAIN releases each exact command and provides the accepted freshly built native CLI SHA. Use the approved Xmake and hidden Windows carrier from the primary checkout. These are four distinct vectors.

~~~text
ws -P tools/workflow/main --offline --cli-sha256=<approved-cli-sha256> codex archive-issues
ws -P tools/workflow/main --offline --cli-sha256=<approved-cli-sha256> codex check-issue-archives
ws -P tools/workflow/main --offline --cli-sha256=<approved-cli-sha256> codex generate-issue-index
ws -P tools/workflow/main --offline --cli-sha256=<approved-cli-sha256> codex check-issues
~~~

Use the approved physical workflow package path in the released Windows argv. Fingerprint Xmake, carrier, route, CLI, the current tracker and applicable archives. Check Win32_Process visibility from the same shell and security context that will run the carrier, actual conflicting writer custody, and the named fresh capture. Require native zero, separate byte-preserved and drained streams, and handback.

Capture generator stdout as raw bytes through the carrier stream copy. Hash the raw bytes without shell text redirection, decoding, newline conversion or reserialization. Confirm stdout contains only generated Markdown before the separate atomic index adoption. Run check-issues after that exact adoption. Check UTC stability, finished-archive identity and closed-only scope before archive-issues, then verify the actual ZIP bytes and feed their real links into generation. Use a separate release for the watch-issues advisory stdin branch, outside this Xmake allowlist. This packet starts no command.

## Aggregate and build R3 · 2027-01-01

Aggregate terminal B4CA4BE2 records 71/71 with signed zero and drained streams, including the previously failing canonical execution case. Build terminal C8B2A64A and postflight C8700D6D bind the zero/drained build, exact installed native CLI 89B588D9 and the tested source snapshot. R1 and R2 remain historical originals. R3 gives no execution credit to the later advisory successor.

Before closure, verify the w16 successor's actual changed reads: a closed issue with a missing or stale daily link must request index sync, a verified pending transfer must retain source ownership until exact destination pickup, and an eligible refresh plus verified closure must apply in one changed batch. Retain hold, conflict and stale-revision refusals. Actual current tracker, archive and derived index commands require their separate releases.

## Scheduler proof · 2027-01-01

The reviewed scheduler Lua subset parsed 7/7, receipt 9633A3F3. Ordinary workflow-scheduling run 749B29FE selected 109 cases, observed 108 and committed zero aggregate completions. Master AA42B6A5 and selection 237A3505 retain the final dispatch-restart failure. J20 owns the fixture correction and independent readback precedes any released retry. The parse result and observed prefix do not establish aggregate scheduler acceptance.
