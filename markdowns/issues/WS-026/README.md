# WS-026 — Artifact consumer accepted mismatched receipt identities

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Workflow Validation; independent Workflow Tooling

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The artifact-current consumer admitted two reproduced false positives instead of binding the exact reviewed receipt pairs.

## Repair and review

Workflow Validation integrated nine exact review-bound receipt pairs at the consumer boundary. Generic writer and runner behavior remained unchanged, with no extra version subprocess. Installed postimage: 413A547DC286855AD8177B5AA187CC2706EB8B8C1C3CEBD3321098AA4399078E.

## Verification

Owner passed 103 isolated cases; Workflow Tooling independently reproduced both old false positives and passed 16 integrated scenarios covering valid pairs, wrong or missing identity and existing freshness/export rejection. Owner receipt: 402525F7F6316D3586108F91248E0CD5A4EC602282079187B9039EB57133D010. Reviewer receipt: 4D77B3B8A74B0AB7BA6214C23A9E8402E9AB4BEE0CEB98D7CA99D652E690653A. Warden verified the installed digest and clean scoped whitespace, then closed on 2026-12-28 at 23:06:59 UTC.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: isolated from the wider WS-005 artifact refresh; both support reservations released after review. WS-005 actual full refresh remained separately open at this closure. Exact individual original false-positive fields: Unknown in the cited disposition.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
