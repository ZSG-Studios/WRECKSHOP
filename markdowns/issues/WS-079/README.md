# WS-079 — Preserve client trial backup custody

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Toolchains

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The P36 backup preflight stopped before copying a valid regular Cargo artifact because the same workspace contained linked names for it.

## Repair and review

MAIN independently verified workspace ownership, the full set of linked names and the ordinary file type. TC22 checked the read-only source, made independent copies, and installed the reviewed role-build change E73A11D1. The original links and general ownership checks were preserved.

## Verification

Warden accepted the verified preflight and independent backup copies for P36. EN58 received the source release at 02:58:17.938 UTC. Actual client profile cost and frame outcomes were outside this closure.

## History

- 2026-12-29 — Initial preflight stopped before copying. MAIN confirmed custody and TC22 completed the scoped backup. Warden closed at 03:00:01 UTC.
