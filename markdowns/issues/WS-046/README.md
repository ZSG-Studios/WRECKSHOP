# WS-046 — Full reader rejects current authority and checkpoint records

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** QA Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The retained Full7 normalizer refused its first applied lane-input record. After that schema mismatch was isolated, the declared crash exposed a clipped B:2 timing trace and the Host checkpoint reader expected an outdated carrier. Owner typing also admitted coercible strings during review.

## Repair and review

QA Evidence added exact applied-row lineage and action checks, including duplicate refusal. For the declared crash the reader retains the complete timing identity header and uses the complete public gameplay stream for checkpoints. Host checkpoint pointers resolve to the cited native authority line, while genuine legacy input retains its legacy path. The installed reader uses explicit null or valid integer owner types and rejects the independently reproduced string-owner cases. Independent RP37R reviewed exact combined reader `0D270C13CEE18589A31608BDAB498A518E58C8C8DF6BB3D24BF6B7E2C39AB0F6`.

## Verification

RP37R passed 16 inert cases. On installed bytes, 19 focused cases, seven original positives, and 49 original refusals passed. The retained Full7 original result `ED582D40F2B47294114B91E5DC64E638C053DED5BA81DE3EBA746B83E20B7283` advanced beyond the lineage and checkpoint failures. It still stopped at an interrupted-worker partial line, with no complete normalized transcript. [WS-047](../WS-047/README.md) covers the receipt-pointer correction. [WS-051](../WS-051/README.md) and [WS-048](../WS-048/README.md) retain separate historical worker and presentation findings.

## History

- 2026-12-29 01:01:12 UTC. The approved reader was installed, and focused installed results were recorded at 01:01:58 UTC. Warden reconciled the reader-scoped closure at 02:12 UTC. The installed verdict took 563.984 seconds from the typed-owner reproduction and 1250.812 seconds from the earlier stock refusal bound.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
