# WS-235 — Launch failures lose their first cause

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Client

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Launch failures could reach the terminal record with only a phase name or an unclassified error. Shared also found that a later failure could hide the first reason, including in preparation and contact-clock failures.

## Repair and review

Client propagated the first supported failure reason through preparation, session and role checks while retaining the existing redaction policy. Shared reviewed the corrected launch controls. Testing & Validation registered the final `launch-failure-keeps-code` case (`9713D3F5`), and Engine accepted that registration by source review.

## Verification

The 2026-12-31 ordinary batch `83E5F1E6` passed all 16 checks with 194 matching input pins. Result `706A8F02` covered first-role failure, provider failure, launch failure and observation refusal. Shared confirmed the original control record. The provider and platform resolver were fixtures. Imported-reader errors could still be unclassified, and failures before record creation produced no record in this proof. If the reason mapping or launch path changes, verify the affected first-failure controls on the changed inputs.

## History

2026-12-31 — Shared returned the earlier correction after finding missing reasons and lost preparation causes. The ordinary batch supported MAIN's later closure within the scope above.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
