# Verification

[Overview](README.md)

## Recorded proof and limits

Both named offline cases, launch-terminal/trial-baseline-admission-wait and launch-terminal/full-b-publication-readiness, have credited passes. Testing recorded current offline proof 3C8AB83F; the Full readiness follow-up was 09216DDF. No passing live FullDisplay proof is established. Next: after MAIN releases current reviewed inputs, obtain actual B publication and baseline within the unchanged cutoff in the applicable FullDisplay original. J37 permits EarlyMovement reuse only where the same original witnesses match; it explicitly withholds WS-081 if applicable Full or trial publication evidence is absent.

## Dated evidence and original history

2027-01-01: Migrated the complete public intake from the pinned issue register snapshot (SHA-256 43D7AB4AAEEDEAA877EC863FA3A460F76A67B741ACBB8CF3EDBEBFC6721EDB6C). Reconciled the existing original-to-proof map dated 2027-01-01. No new execution or independent live closure is claimed. Earlier intake, including original timestamps, evidence identities, reviewers and historical holds, is retained verbatim below. Historical status and holds describe their original scope; the current state is stated above.

```text
| WS-081 | RQ76 reproduced a missing B publication when the client baseline reached stdout before the Host writer flushed the corresponding row. | Networking | FIXED, UNPROVED (wave 1, accepted by Server source review). Proof: `launch-terminal/trial-baseline-admission-wait`. Live proof still required. Earlier: TB55 owns the bounded readiness repair and RQ77 independently replays it. Preserve the original cutoff and refuse duplicate or contradictory rows. Verify actual use before closing. Audit: the same race remains at `daybreak/trial_startup.lua:222`, which asserts an admission row the Host writer has not flushed. The launcher also reads Host ticks from that buffered journal; its lag is unmeasured. BATCH-H1b: `trial-baseline-admission-wait` passed (Testing credit); the live run remains. `full-b-publication-readiness` not run in BATCH-H2 (no recorded review). Engine now accepts it (BEC069AB, unit 2AD7AFDE; by reading). Missing: its run, then the live run. H2 follow-up: `full-b-publication-readiness` passed (09216DDF, Testing credit, offline). Both offline cases are now credited; only the FullDisplay run remains. Testing today: both offline cases current (3C8AB83F). |
```

## Source preservation

2027-01-01: Previous public page identity 0905463DB32C23F8E955CA2C2886C5C4617BB0B9E9561EF91F267ECCF27BA717. The complete public intake and historical disposition are preserved in this folder. No new test or runtime result was produced during consolidation.
