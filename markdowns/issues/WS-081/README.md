# WS-081 — B publication readiness

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Networking
**Next** After MAIN releases matching reviewed inputs, join the actual B publication and first baseline in the applicable credited FullDisplay original.

## Finding

RQ76 reproduced a client baseline reaching stdout before the Host writer flushed the matching B publication. Host journal lag was unmeasured. Duplicate or contradictory rows must still refuse.

## Repair and review

TB55 owns the bounded readiness repair; RQ77 independently replays it. Server accepted the wave-1 correction by source review. The trial startup race was also identified. Current trial_startup.lua identity: 86AB3D908F4010C9109A51C0E457BA8A66450DAF7DF6E1C051F724D0CEF9E206. The Engine review BEC069AB named full-b-publication-readiness unit 2AD7AFDE. Matching latest combined-input reviewer: Unknown; do not transfer an earlier review across changed bytes.

## Verification

Both named offline cases, launch-terminal/trial-baseline-admission-wait and launch-terminal/full-b-publication-readiness, have credited passes. Testing recorded current offline proof 3C8AB83F; the Full readiness follow-up was 09216DDF. No passing live FullDisplay proof is established. Next: after MAIN releases current reviewed inputs, obtain actual B publication and baseline within the unchanged cutoff in the applicable FullDisplay original. J37 permits EarlyMovement reuse only where the same original witnesses match; it explicitly withholds WS-081 if applicable Full or trial publication evidence is absent.

## History

2027-01-01: Migrated the complete public intake from the pinned issue register snapshot (SHA-256 43D7AB4AAEEDEAA877EC863FA3A460F76A67B741ACBB8CF3EDBEBFC6721EDB6C). Reconciled the existing original-to-proof map dated 2027-01-01. No new execution or independent live closure is claimed. Earlier intake, including original timestamps, evidence identities, reviewers and historical holds, is retained verbatim below. Historical status and holds describe their original scope; the current state is stated above.

```text
| WS-081 | RQ76 reproduced a missing B publication when the client baseline reached stdout before the Host writer flushed the corresponding row. | Networking | FIXED, UNPROVED (wave 1, accepted by Server source review). Proof: `launch-terminal/trial-baseline-admission-wait`. Live proof still required. Earlier: TB55 owns the bounded readiness repair and RQ77 independently replays it. Preserve the original cutoff and refuse duplicate or contradictory rows. Verify actual use before closing. Audit: the same race remains at `daybreak/trial_startup.lua:222`, which asserts an admission row the Host writer has not flushed. The launcher also reads Host ticks from that buffered journal; its lag is unmeasured. BATCH-H1b: `trial-baseline-admission-wait` passed (Testing credit); the live run remains. `full-b-publication-readiness` not run in BATCH-H2 (no recorded review). Engine now accepts it (BEC069AB, unit 2AD7AFDE; by reading). Missing: its run, then the live run. H2 follow-up: `full-b-publication-readiness` passed (09216DDF, Testing credit, offline). Both offline cases are now credited; only the FullDisplay run remains. Testing today: both offline cases current (3C8AB83F). |
```

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
