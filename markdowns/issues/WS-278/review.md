# Review

[Overview](README.md)

2027-01-01 · J30's original finding is a static review, with no process start or runtime failure credited.

- J07 handed back repair revision 719C478E and the [issue repair tests](../../../tools/workflow/main/tests/issue_repair.rs) EBB0F31A. Their scope is phase-specific pointers, receipt IDs and refusal of misplaced legacy behavior.
- J34 handed back desk revision 344CE174 and the [issue desk tests](../../../tools/workflow/main/tests/issue_desk.rs) 7BBA31D6. Their scope is pointer-only checkout and messages, operational handbacks and retained historical readability.
- J41 handed back workspace revision D24BCB08 and the index generator/checker entry points. The actual workspace revision at Warden readback was 03EF5919. Rebind the later bytes when verifying the integrated aggregate. Earlier revision review applies only to unchanged paths and behavior.
- J17 handed back RPC revision 03AD2F89 and the [issue context tests](../../../tools/workflow/main/tests/issue_context.rs) 9734BFEB against an earlier workspace revision, 259327BE. Their scope is explicit and inferred issue context, issue-folder revisions and consistent CLI/MCP dispatch. Recheck the current workspace interaction before carrying that result.

Independent verification of the entire installed combination on the real tracker is unknown. A later change to any bound module, test, issue parser or tracker input requires review only of the affected scope.

2027-01-01 · R1 49-file reviewed input set F799C7C8 remained bound to the failed aggregate. The three failed tests reached separate fixture, request and selector boundaries. Their retained originals define the rerun requirements; no reviewed R1 source hash proves a corrected result.

## R2 and subsequent source review

2027-01-01 · R2 terminal EF5E963D and postflight 09066AF6 bind original stdout 290B92D0. Pointer-only request and claim coverage, the maximum literal selector and archive metadata cases passed. The residual issue_execution.rs:159 assertion expected true and observed null. J04's independent check covers the preserved assertion, child cleanup and downstream release. J17 owns the response repair, J26 the archive comparison, J41 the indexed canonical comparison and J09 the advisory watch request.

The dated archive scope is independent of derived index state. Finished UTC archives remain immutable, the active day can accumulate eligible closed evidence, and rollover must not silently reassign the requested date. A snapshot binds exactly the four canonical text files. The new watch branch is advisory. It accepts one bounded JSON input, compares the relevant canonical state and grants no file write or ownership.

## Public issue phase review

2027-01-01 · J31 reviewed J41's public `issue-start` and `issue-finish` dispatch in `main.rs` (`11BFA1B2`), the `workspace.rs` adapter (`C6530629`), and the canonical folder reader in `issue_pages.rs` (`5EF89F17`). The baseline binds the issue ID, phase, original page length, and revision of all four canonical files. Completion requires a substantive append and returns the updated revision and phase path. The public dispatch bypasses paired desk setup. The paired request continues through workspace initialization and requires both MAIN identities.

The [focused issue update test](../../../tools/workflow/main/tests/issue_update.rs) (`154C4D5224DAD22F9F47A198232ECEB7FAAC884370B7AA67658E66544B6B072E`) reuses `tests/support/mod.rs` (`6DF26C4F`) and its isolated CLI fixture. It creates two synthetic canonical issue folders and exercises phase start, exact wrong-ID and wrong-phase refusals, unchanged, malformed, other-page and whitespace refusals, and a substantive review append. It checks the result against the next baseline, verifies that the issue index and private state remain absent, and exercises paired refusal with only a Codex identity. The fixture uses no project issue records, actual roster, or actual queue.

The existing [Xmake task](../../../tools/workflow/main/xmake.lua) (`642ED021`) selects the test by file stem with `xmake ws -P tools/workflow/main --offline test issue_update`. Source review only. A focused pass and its original terminal remain due after MAIN releases the integrated inputs.

## B16 independent public phase review

2027-01-01 UTC · Reviewed the public WS-278 review path against the WFOC35 executable 445BA300 and source revisions main.rs 11BFA1B2, workspace.rs C6530629 and issue_pages.rs 5EF89F17. The direct Codex dispatch reads the four canonical issue files before generating the phase baseline. Finish checks the original review prefix and all three sibling files against the baseline before validating the appended text. The fixture at issue_update.rs 154C4D52 covers unchanged and whitespace-only refusal, wrong issue and phase, sibling drift, and successful append. Source review found the route suitable for the ordered real-tracker proof. The proof requires the original refusal receipt and the successful finish receipt with the updated folder revision.
