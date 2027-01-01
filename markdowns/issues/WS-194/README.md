# WS-194 — Correct Windows process admission classification

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing & Validation

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The Windows admission check refused ordinary verification before starting its native child because it could not establish the role of an observed background process. A second zero-start record concerned a process that exited during observation.

## Repair and review

Testing & Validation corrected the scoped classification with input from Workflow Coordination. Workflow Validation reviewed the adopted classifier `E0AE9448` and control `BB5D3A4C`. The revised check continued to refuse ambiguous activity.

## Verification

Control `67251ECF` passed 30/30. The subsequent ordinary Windows run passed both admission screens and started Xmake. The original zero-start records `7A0956E2` and `A3AC5FBD` were retained, including the intended refusal for ambiguity. The proof covered this admission scope only.

## History

- 2026-12-30. Warden closed the P1 admission finding at 17:50 UTC. Later P2-specific zero-start records `BB147C71` and `06F1B3BD` were retained under the same issue. A corrected P2 run was admitted at 20:01 UTC. That admission did not establish P2 completion, P3 admission or live behavior.
