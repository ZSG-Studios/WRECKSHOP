# Review

[Overview](README.md)

- 2027-01-01 · Independent review is pending. Review the issue and finding evidence, writer release, and legacy ledger replay.

## 2027-01-01 — Independent i37 source review

Reviewed on base `eb71d7399093866ad031a41db1519c8a158bf0cc`. The scheduler input identities at the original review were delivery `CE1B425BB5EBCD24F66390624A7BAB24CCA2AE7C2306DCDD3224044859FA8E6F` and intake `5F8ABE53507D64D2ED26A36A8BF16B4D32DCF7B6E4FA49D92FE329C1BE80152A`. The WS-278 companion output came from [issue_pages.rs](../../../tools/workflow/main/src/issue_pages.rs) at `5EF89F17BC0A4FCAB92666CE769037B82443599D128C528D17F8D1526E33FF36`. No runtime checks ran.

### Confirmed findings

1. **Finish evidence was weaker than the canonical phase check.** [Completion binding and revision check](../../../tools/pipeline/domains/scheduling/delivery.lua) at the reviewed `completion_records` and `issue_revision_matches` verifies the finish object's fingerprint, path, revision and live append boundary. It does not establish that the append passed the Rust issue-page validator. In particular, Lua requires non-whitespace addition while Rust also refuses placeholder-only additions, disallowed control characters and duplicate issue metadata. Require equivalent substantive validation or independently verified canonical finish evidence at admission. Keep replay of previously accepted history separate from live admission.
2. **Issue-scoped aliases could enter the planner without completion evidence.** [Intake](../../../tools/pipeline/domains/scheduling/intake.lua) originally rejected canonical completion IDs on the no-delivery path, but did not classify the current assignment's dispatch record when the work ID was an alias. Under delivery, `recover` checked an alias only when its exact pin already existed in the managed ledger. This left current issue-linked work with no qualifying ledger attempt able to reach `eligible_work`, which treats a matching completion ID and input pin as complete. Apply the same assignment classification to both paths. Keep canonical folder IDs exact and distinguish legacy work from current issue-bound work.
3. **Legacy writer release has no issue-completion handoff.** A legacy `RELEASED` record blocks same-input replay correctly. Its work object lacks `CompletionCheck`, which means `completion_records` cannot accept a later completion observation for that historical attempt. Preserve the release and the no-resend rule. Where legacy issue work still needs closure, require a reviewed completion-evidence attachment or an explicit held reconciliation path that does not rewrite the old ledger or reactivate the assignment.

### Changed inputs awaiting re-review

Follow-up source readback saw delivery `8162D6736148E371D472A2C76A09D4F2874645FBC053A3CAD5AA5F42D6843EDB` and intake `A30291313929061A43AC1CC862CE3C75EA2A262A67ADFD9A84ED9EFEEE1A3B56`. The exact three-digit folder recognition matches the Rust folder rule. Finish fingerprint comparison is present, but substantive validation is still weaker in that snapshot. The new no-delivery guard also blocks a currently routed dispatch alias, and the delivery guard now requires checks for current dispatched input pins unless an exact legacy non-issue release qualifies. Those changes narrow finding 2 and need independent re-review with the current alias, missing-Delivery, stale-input and conflicting record controls. The legacy non-issue exception preserves old work; legacy issue completion still needs an explicit disposition. No workflow run or closure is credited by this review.

## 2027-01-01 — Independent Windows scheduler review

QA Evidence reviewed delivery.lua 33533533, intake.lua 98641372, dispatch-thread.lua 26005DB6 and dispatch-bundle.lua 1362861A on eb71d739. The current assignment must match the completed attempt by input, record, issue, phase, starting path and baseline. Completion rechecks the finish digest and all live page revisions. The controls reject unchanged, placeholder, control-character and duplicate metadata additions, stale evidence and same-pin retargeting. They also restore the original assignment and accept its valid update, including a separate finding on non-issue work.

A release ends writer ownership. A saved legacy issue pin still requires evidence when the current alias loses its dispatch. The regression requires reconciliation without a plan or checkpoint for an unsupported claim, preserves the ledger and prevents another offer. The historical operational alias remains a separate non-issue compatibility case. Recovery lookup considers retired envelopes when deciding whether a short wake is ambiguous.

The failed helper-only fixture 1648E229 claimed completion for a dispatched row without a ledger observation. The corrected fixture D5F974F9 first requires refusal, then removes only that row's dispatch to model independently completed work. It checks that C alone receives the helper offer, A and C remain claimed, B stays completed and no repeat offer occurs. The completion requirement remains intact.
