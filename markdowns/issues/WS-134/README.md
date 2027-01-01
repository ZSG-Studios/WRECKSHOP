# WS-134 — Contact startup rejects a crossed original before assignment

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds, Testing & Validation and Daybreak

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

QA69 showed that proposed contact startup could accept an original from the wrong selection and write its assignment.

## Repair and review

The contact barrier now reopens and verifies the immutable Host document before assignment. QA70 independently verified the held TB76 refusal and unchanged assignment storage. The later START8R check ran the actual barrier against its selection-bound input. Shared fixture routing and the expected catalog changed relative to the earlier test, and Warden found no mismatch in the directly reviewed case or contact producer inputs.

## Verification

START8R 4BFDE15C, master 589763D0, selection 3 08CBA8E6 and producer inventory selection 7 passed. The positive used authored A and passive B. Four original, Host, script and repeat refusals preserved assignment state. Live ContactDenial remains a separate proof obligation.

## History

2026-12-30. Warden recorded bounded closure on the newly admitted START8R originals. WS-070 and WS-051 retained their separate caller and worker proof.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
