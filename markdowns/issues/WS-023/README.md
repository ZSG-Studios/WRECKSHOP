# WS-023 — Full verifier admitted an invalid evidence ordering

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Evidence; independent Release QA

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

RQ46 found two false accepts in the proposed Full reader: reversed B:1/B:2 native admissions and a canonical crash-away checkpoint mislabeled as an ordinary confirmed-tick observation. The retained grouped closure does not explicitly assign each counterexample to WS-023 versus WS-024; that individual mapping is Unknown.

## Repair and review

EV38 required actual A:1 then B:1 then B:2 native admission order, corroborating the retained first-B identity and sequence and any witnessed prior retirement. It also enforced the frozen canonical crash-away expiry observation. See the shared repair and exact reviewed reader identity in [WS-021](../WS-021/README.md).

## Verification

RQ47 rejected both previously accepted counterexamples and passed all 22 frozen independent controls on reader 40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C. Independent verdict: 3DC730078BAC4306348ABAC90BDDBF3D2AFA2F881FFFCD12AA6A88B1CA8C0759. RQ48 verified the installed reader and fixture aggregate. Warden grouped closure: 2026-12-28 at 23:06:14 UTC.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: separate verifier finding recorded from RQ46; the earlier proposed reader and 20/22 result remain failed evidence. EV38 superseded that candidate. The 2026-12-31 reconciliation resolved later uncertainty about the missing individual closure sentence by citing the grouped closure. No live timeout acceptance.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
