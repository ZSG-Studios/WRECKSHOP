# WS-024 — Canonical crash-away evidence could be bypassed

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Evidence; independent Release QA

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The RQ46 proposed-reader review found that a canonical crash-away checkpoint could pass with the wrong observation kind and without the required expiry or native retirement evidence. The same review found reversed native admissions. Exact allocation of these two findings between WS-023 and WS-024 is Unknown in the grouped historical disposition.

## Repair and review

EV38 required one canonical sample, one phase and one expiry signal with the exact planned selector; omission, duplicate alias or mislabel could no longer bypass the gate. Native admission and retirement ordering was also bound. Full retained its genuine timeout and observed-idle requirements; the separate variant expiry comparator was unchanged.

## Verification

Reviewed reader 40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C passed RQ47 independent 22/22 and RQ48 installed verification. The trace fixture covered seven positives and 49 expected refusals; the aggregate emitted 122 ordered PASS rows and eight successful suites. Grouped Warden closure: 2026-12-28 at 23:06:14 UTC. See [WS-021](../WS-021/README.md) for terminal identity.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: original false accepts preserved; EV38 replaced the failed candidate, EV39/TI46 integrated it and RQ48 verified adoption. Later missing-closure uncertainty was resolved by the 2026-12-31 ledger reconciliation. Live expiry/rejoin evidence remained separate.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
