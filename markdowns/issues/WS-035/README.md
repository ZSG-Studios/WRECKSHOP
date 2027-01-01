# WS-035 — Require a visible process census and a single checked Git executable

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Workflow Tooling, Startup & Selection and Workflow Validation, with MAIN admission

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

DB67 refused before invocation because required process visibility was unavailable. The exact missing field is Unknown. D23 also refused during inventory preflight with zero selected or executed cases. Later, the operator combined two Git executable resolutions and refused before Xmake.

## Repair and review

Workflow Tooling bound Git to one literal checked executable and scoped admission to a complete process census from the invoking context. Startup & Selection and Workflow Validation reviewed the preflight and operator fragment. Missing visibility and unresolved process ownership continue to refuse safely.

## Verification

The G7 unresolved-process screen refused with zero starts. Reviewed caller controls passed 12/12 and 6/6. The NINE-G10 original (operator F5DC6510, terminal C850CFF8, scope BD825FFF, reviewed family 789D32F0) had two fresh same-context screens and exited zero with 9/9 results. Workflow Validation verified the original screens and clean handback; MAIN confirmed the pass. All 517 G10 source-manifest files matched. Launch preflight 9E3EC949 was verified separately at closure. The separate root-match finding is WS-236.

## History

2026-12-28–30 — Preserved DB67, D23 and subsequent zero-start visibility refusals. The combined executable resolution failure remained distinct from unavailable process visibility. 2026-12-31 — Warden closed the scoped repair at 10:23:38 UTC. Testing & Validation accepted the closure and recorded reopening if the first subsequent release preflight reports missing visibility. The Daybreak audit noted the need for a fresh census; the closure treats that as a prerequisite for each future release. No later reopening verdict is established here.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
