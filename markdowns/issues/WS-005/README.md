# WS-005 — Tool refresh and runtime cache validation

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Workflow Tooling, with MAIN acceptance and Networking review

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The tool refresh lacked complete same-input and cold/warm receipt validation. AD18 retained partial 8/9 evidence, C# and Luau cold compiles, a Zig builtin.zig write failure and no warm batch. Sole underlying cause is Unknown.

## Repair and review

The candidate was integrated and passed 13 inert checks, but that did not initially close the real refresh obligation. AD19 subsequently completed the same-input check and warm ABI path. MAIN inspected 18 pinned compiler/linker pairs, 11 exact output identities and four cold/warm joins. NG8 independently matched runtime keys/modules across three batches and both Zig receipts.

## Verification

MAIN acceptance verified 2026-12-28 23:28:26 UTC at tool and Windows fixture scope: AD19 check and warm ABI each exited zero for all nine languages, including separate Zig receipts. NG8 matched 494 ABI cases and 77 native names. The isolated subprocess count changed from 25 to 14; no speed or sole-cause claim follows. No live qualification. Exact combined final source digest: Unknown.

This is historical closure on the named original inputs only, not current-source qualification. Changed bytes require only affected review and verification to be refreshed. No new check is owed solely by this history migration; a changed affected input or newly observed regression is the trigger for reassessment.

## History

2026-12-28 22:28:31 UTC: integrated candidate and 13 inert checks, real refresh still pending. 23:06:59 UTC: WS-026 consumer boundary closed separately; WS-005 remained open. 23:28:26 UTC: later successful originals and independent review supported the scoped closure, retaining AD18 failures.

2027-01-01: Dedicated public history page created from the cited Warden disposition. No execution, re-review or new closure credit. Original register snapshots supplied no individual intake row for this ID; unavailable facts remain Unknown.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
