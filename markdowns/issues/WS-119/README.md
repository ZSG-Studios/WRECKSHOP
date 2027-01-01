# WS-119 — Host anchored contact startup order

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Daybreak
**Next** After reviewed setup and MAIN release, prove Host anchor then A script digest then A slot then B request in one closed original.

## Finding

The proposed contact startup asked for an A script hash before Host startup even though the running original Host supplies the script anchor.

## Repair and review

contact_startup.lua waits for the original Host anchor and A assignment before B. Current source identity is 7CB724201BE38455D1CE75F9F86E4D59AFE5E0462EE553525CA492D61D49DABF. Independent review identity for those exact current bytes: Unknown. Preserve A-first order and the original slot requirement; no new scheduling or admission rule is introduced.

## Verification

Still missing: the original order Host anchor, A script digest, A stored slot, then B request, plus closed Host/A/B receipts. After reviewed setup and MAIN release, existing ContactDenial row 7 is the smallest stated carrier and may share WS-114 proof on the same original. J37 also requires both baselines before first offer and matched role/peer/epoch and original capture evidence. No source hash or offline recorder pass substitutes for that runtime order.

## History

2027-01-01: Migrated the complete public intake from the pinned issue register snapshot (SHA-256 43D7AB4AAEEDEAA877EC863FA3A460F76A67B741ACBB8CF3EDBEBFC6721EDB6C). Reconciled the existing original-to-proof map dated 2027-01-01. No new execution or independent live closure is claimed. Earlier intake, including original timestamps, evidence identities, reviewers and historical holds, is retained verbatim below. Historical status and holds describe their original scope; the current state is stated above.

```text
| WS-119 | The proposed contact startup requires an A script hash before Host starts, but the script’s anchor can only come from the running original Host. | Daybreak | NEEDS LIVE RUN. `contact_startup.lua` waits for the Host anchor and A assignment before B. Missing: the original order (anchor, A script digest, A slot, B request) and closed Host, A and B receipts. Same run as WS-114. |
```

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
