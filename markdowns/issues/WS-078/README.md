# WS-078 — Verify distinct original Full baselines

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The original Full baseline reader could accept incorrect or substituted A and B baselines when the compared records agreed with each other.

## Repair and review

EV59 matched each first baseline against independent expectations for its role and against its original capture and admission. The reviewed cases distinguished A at −100 with no owner and zero contacts from B at +100 with A as owner and one contact. The reader also checked the original body, revision, and admission order.

## Verification

AD24 independently reconciled EV59 source D3039F89, fixture 37A0D574 and result 87A3A947. Both positive cases and 37 refusals matched in declared order. The prior false acceptance was preserved. This was reader proof on synthetic inputs. The live Full baseline and actual role order remained under [WS-048](../WS-048/README.md).

## History

- 2026-12-29 — AD23 found the defect at 02:50:51 UTC. Final corrected synthetic evidence was released at 02:55:17.626, 266.626 seconds after detection. Warden closed the reader scope at 03:00:01.
