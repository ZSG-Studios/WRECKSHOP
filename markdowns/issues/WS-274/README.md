# WS-274 — B22 role verification cost

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** J04, with J27 and J24 independent review

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Ordinary Windows B22 run 9C372AE9-368A-4112-87A1-35DB4E732206 passed 13 of its 36 cases, then failed selection 14, launch-entry/role-verification-cost. The retained diagnostic reports that Server and client publication inputs differ. The historical producer of that mismatch is unknown.

## Repair and review

J04 installed the single-selector repair at 2AC894F9, replacing A1628F87. J24 independently tied original Server inputs 1E07CD33 and Client inputs 294DAC2F to their valid, distinct publication receipts and common helper 2F0F32F8. The additional Client startup protocol explains the difference. The revised predicate checks role order, each role's digest and the shared helper. Equality is required only for the compact profile. The eight local controls cover ordinary equal and distinct inputs, compact equality and mismatch, common-helper mismatch, role crossing, missing source identity and restoration. J24 independently matched the installed correction and retained per-role receipt checks.

## Verification

Retain original failure 955CDBE7, master 158FFA5C, selection C0B3C2D3 and leaf 5D4BD1BB. The repaired original selector passed as retry selection 1 in 9872E782, AEFE56D1. Launch evidence 62EF4547 and distinct Server and Client role cost receipts 42102C36 and 212C4B46 establish this case. The failed inherited-selection case and its unstarted siblings consume separate fixture evidence and do not block this scoped closure.

2027-01-01 · The ordinary repaired role-verification-cost case passed in retry 9872E782, selection AEFE56D1, with retained cost proof 62EF4547. Original B22 had 13 earlier passes. Recovery passed 20 selections before the distinct Cargo failure described in [WS-280](../WS-280/README.md), so complete B22 remains unresolved.

## History

- 2027-01-01 · Recorded original B22 case-14 failure and 13 preceding passes.
- 2027-01-01 · J04 installed and released the one-file correction. The postimage was rehashed. No repaired runtime result is recorded.

2027-01-01 · J24 matched installed 2AC894F9 and reversed only the predicate and wiring changes back to A1628F87. Real per-role measurement, readbacks and cost intervals are intact. J31 confirmed the descriptor and registration did not change. J12 compared the Lua inputs and found one changed source and no added or missing paths. The separately released ordinary retry then passed this exact case. Warden accepted the scoped repair on 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
