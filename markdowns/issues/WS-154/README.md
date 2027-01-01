# WS-154 — Refuse a job after its release is withdrawn

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** MAIN and Toolchains

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The skill validator started at 12:51:54 UTC on 2026-12-29, after the concurrent layout failure at 12:51:48 and MAIN's cancellation at 12:51:51. The operator checked the queue early, missed the applicable cancellation wording and did not reconcile the peer result before starting. Whether the operator could see the cancellation at the earlier read is unknown.

## Repair and review

Toolchains corrected the invocation sequence to reconcile the named release and authoritative peer outcomes immediately before each start. Warden accepted launcher revision `58D24197`, which requires a named release and refuses withdrawn, absent or completed releases before creating a run folder. MAIN recorded the withdrawal rule for the queue.

## Verification

GATE-154 retained three refusal outputs, three absent run folders and a successful positive gate control. The gate checks once before start. In those controls, dated-only withdrawals were refused because there was no matching active release line. The original late validator exited zero and received no batch credit. This issue is separate from WS-149.

## History

- 2026-12-29 · Batch B1 was cancelled before the validator started. Toolchains documented the corrected procedure.
- 2026-12-30 · The issue was removed in a handback before qualifying evidence was available and was reopened.
- 2026-12-31 · Warden initially withheld closure pending original refusal evidence and a recognized withdrawal rule. After reviewing the retained GATE-154 controls, Warden recorded closure.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
