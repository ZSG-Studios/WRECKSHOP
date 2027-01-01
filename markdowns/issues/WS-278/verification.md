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

## R4, WCLI21 and WARCH22 · 2027-01-01

R4 aggregate EBFF7162 passed 76/76 with signed zero and complete drains. Build terminal 777F3E34 verified executable 2371863F on those pins. WCLI21 terminals 95A69C69, 13A19FBC, D6B872F6, 4358FD75 and 49D7679F accepted the respective refusal controls for missing SHA, wrong SHA, disallowed command, nonexact command and missing offline mode. Each negative retained the carrier rejection and no accepted native CLI start. This does not verify successful public commands against the actual tracker.

WARCH22 terminal E8232D79 records the first real archive command: exit 1, fully drained, zero ZIPs published. The parser refused WS-039 for unexpected text or duplicate metadata outside the issue sections. The date-history placement is being corrected in the assigned overviews without changing the closure and archive dates. The repeat, generator and index adoption gained no credit. Require a fresh accepted tracker roster, successful archive write, idempotent second pass, byte-exact index generation and separate checker proof.

Scheduler 749B29FE remains 109 selected, 108 observed and zero completed in the aggregate; parser 9633A3F3 remains 7/7. J20 owns the final dispatch-restart correction. Neither R4 nor WCLI21 grants scheduler or real archive acceptance.

## In-place startup and issue intake · 2027-01-01

The [startup and issue intake section](../../../AGENTS.md#startup-and-issue-intake) requires public startup in the verified existing checkout and points to Voice's [same-turn issue updates](../../team.md#same-turn-issue-updates) for canonical intake before accepting issue work. It covers newly confirmed defects discovered during non-issue work. Local work can proceed without pairing where authorized. Ownership transfers require pairing and actual destination pickup on the exact assignment, scope and revision.

Source inspection confirmed the startup rule and its link to the shared same-turn section. Execution enforcement is unverified. On an exact MAIN release, bind the current workflow sources and executable and verify that in-place startup works with the real checkout and existing identity, that issue acceptance refuses a missing or unmatched canonical record, and that a defect found in a non-issue turn reaches its canonical folder before the affected work is accepted. Cover the positive intake on the same turn, the local path without pairing, and an actual transfer held until the paired destination picks up the exact current revision. Preserve the original outcomes and confirm the procedure creates no shadow backlog, synthetic ownership or automation. This does not replace the outstanding scheduler, archive or real-tracker proofs.

## Targeted workflow tests · 2027-01-01

WFOC35 passed 27 of 27 Windows cases on the 52 inputs in 035D9116. Each command exited 0 with complete output, no ignored or filtered cases and no visible windows.

| Target | Passed | Original result SHA-256 prefix |
| --- | ---: | --- |
| issue_update | 1 | 166DE0F3 |
| issue_watchdog | 7 | 6144120F |
| issue_archive | 5 | D2E7D283 |
| issue_pages | 11 | 4E5EF10C |
| issue_context | 3 | 78BC9919 |

The issue update test checked that the assigned phase must gain substantive content. It rejected stale records and changes to the wrong issue or phase. The other four targets covered the watcher, archives, issue page validation and issue context in isolated fixtures.

Receipt AEC6FD2F binds the executable produced by the first target (445BA3000CF8CF13D8BE02AF59997A33980FDC40E9D0404E6F15E4F49C7EDDD2) to the same Cargo artifact, both dependency records and all 11 source files. All five test executables referenced that image. The prior R4 image 2371863F was preserved. Real archive publication, repeatability, index generation and checking against the current tracker remain separate checks. The scheduler and advisory workflow checks remain open.

## B16 verification · 2027-01-01

### Executable and test scope

Rehashed the current WFOC35 manifest 035D9116 and all 52 named inputs with zero drift. Join AEC6FD2F and five original passing terminals 166DE0F3, 6144120F, D2E7D283, 4E5EF10C and 78BC9919 bind 27/27 focused cases to current executable 445BA300. The issue_pages original exercises refusal of a future Archive UTC in reads_archive_metadata_and_refuses_inconsistent_lifecycle_dates. The issue_update original demonstrates the unpaired local phase and refusal of a transfer request without the current Claude MAIN identity. It supplies no evidence of an actual transfer or destination pickup.

Rehashed the R4 aggregate terminal EBFF7162 (76/76, signed zero, drained), build terminal 777F3E34 and preserved executable 2371863F. Rehashed predecessor R3 aggregate B4CA4BE2 (71/71, signed zero, drained), build terminal C8B2A64A and postflight C8700D6D binding 89B588D9. Among the 48 pinned Rust source and test inputs, four R4 files now differ (archive, issue pages, CLI dispatch and workspace) and six R3 files differ (those four plus watchdog and its fixture). The R3 and R4 aggregates remain passing evidence for their own pins. The focused WFOC35 wave covers the current changed surfaces. A fresh exhaustive Cargo aggregate on 445BA300 was outside this release.

### Real public phase and scheduling

B16 review phase terminals 345C32CD, CC6F232E and 12AE601E returned signed 0, 1 and 0 with drained streams on executable 445BA300. The first call returned the current review baseline. The unchanged finish reached the exact substantive-record refusal while all four pages held their original bytes. After the scoped review append, finish accepted the same baseline and returned revision F319EEAB, with the other three pages unchanged. This proves the current checkout’s local public phase path. No cross-chat action occurred.

Ordinary offline Windows scheduler DD4AD6D0 (master 2D7677F3, signed terminal EDC8490C) selected 109, observed 101 passing leaves, failed at dispatch-helper-only on ordinal 102 and committed zero completions. The retained failure was Missing reviewed handoff on the helper-only fixture. The reviewed fixture correction D5F974F9 kept existing delivery 33533533, dispatch-bundle 1362861A and dispatch-thread 26005DB6. Corrected run A42B1CB3 (master BB5A16F1, selection BC09F5F4, signed terminal B7953196) passed and committed all 109. The two results describe distinct snapshots.

### Local archives and derived index

The five guarded Warden commands returned signed zero with complete drains and empty stderr on the admitted frozen corpus 6B791F5F. Terminal identities in execution order were FEB28BCC (first archive), E3E4F617 (repeat), 0D6492EA (index generation), B64218DA (stored index check) and 0E9EA7F7 (archive check). The first archived five days. The repeat wrote nothing and preserved all five digests in 9BC3BF5E. Independent readback matched all 896 members to the frozen closed pages, in daily closed counts 26, 64, 49, 47 and 38. The active January 1 archive was provisional. Raw generated stdout and the installed index matched byte-for-byte at 1DED90F3, including the actual archive links. The stored checker read 224 closed and 77 open across 301 issues, including one Stage Two pointer. This establishes the frozen local tracker operation before later issue updates. No external publication occurred.

### Local advisory replay

The released direct watch-issues calls on 445BA300 both exited zero with drained streams and empty stderr. First terminal 2E954A5D (request 8F190B8C, stdout AC86A5E2) returned sync at F319EEAB from the approved historical WATCH23 sealed Entry 5817EB0F. Repeat terminal F32048DA (request 9DA0E131, stdout 01D8B9C2) returned unchanged at the same revision. The repeat carried the first response’s replacement Entry with identical current input and change events. The original J44 intake line 95039F95 is missing. This is a new replay of the retained historical Entry; it provides no reconstruction of that lost intake, persistence of the advisory response or proof of an actual transfer.
