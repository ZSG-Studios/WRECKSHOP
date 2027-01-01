# Repair

[Overview](README.md)

## Original finding

The artifact-current consumer admitted two reproduced false positives instead of binding the exact reviewed receipt pairs.

## Recorded correction

Workflow Validation integrated nine exact review-bound receipt pairs at the consumer boundary. Generic writer and runner behavior remained unchanged, with no extra version subprocess. Installed postimage: 413A547DC286855AD8177B5AA187CC2706EB8B8C1C3CEBD3321098AA4399078E.

## Dated repair record

2026-12-28: isolated from the wider WS-005 artifact refresh; both support reservations released after review. WS-005 actual full refresh remained separately open at this closure. Exact individual original false-positive fields: Unknown in the cited disposition.

## Public change references

Historical consumer change: tools/tests/consumers-built.ps1, installed SHA-256 413A547DC286855AD8177B5AA187CC2706EB8B8C1C3CEBD3321098AA4399078E. Applied by Workflow Validation and independently exercised by Workflow Tooling before Warden's 2026-12-28 closure. The reviewed nine exact receipt pairs bind the consumer to the expected artifact identities; wrong or missing fields cannot satisfy freshness through the earlier false-positive route. Generic writer and runner were unchanged. Checked preimage, individual changed lines and immutable commit for this adoption: Unknown in the cited disposition. The recorded postimage and independent owner/reviewer receipt identities above delimit the historical fix; no substitute executable or speculative diff is supplied.
