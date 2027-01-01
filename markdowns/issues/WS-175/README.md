# WS-175 — Bind managed guest replay to compiler and worker evidence

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Native Guests

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Managed guest replay needed to bind the compiler evidence, selected payload and original worker run. The first explicit replay refused before selection because the input supplied a flat object; the second reached the selector but refused because the full Git input identity had changed.

## Repair and review

The replay control joins the managed compiler and worker evidence. It refuses foreign, missing, late and start-shifted compiler records and a changed payload. Native Guests independently matched the case postimage `4F8526D5`. The final replay used a suite-keyed input object and a fresh ordinary ABI original bound to the actual Git inputs.

## Verification

Managed original matrix `A275C601` passed 9/9. Fresh ordinary ABI master `C72A5991` passed six cases and 494/494 checks. The separate original-backed worker-case-coverage replay passed 1/1 and exited zero (terminal `B6D1899E`, master `96F38717`). MAIN matched original artefacts and input custody throughout. Failures `65EB5ED5` and `AF125DCB` remain historical. Trigger for recheck: changed compiler, worker, payload or full source identity requires a matching ordinary producer and replay.

## History

- 2026-12-30 — Source and negative cases were reviewed, both early replay refusals were retained, and Warden recorded closure after the fresh ABI run and explicit replay passed.
