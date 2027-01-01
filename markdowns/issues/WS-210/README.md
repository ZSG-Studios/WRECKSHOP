# WS-210 — Disconnect a link after refused admission

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The server silently discarded an admission error, leaving the client waiting on a link that could not join. The existing lifetime limit on distinct players was an example of a refusal that could reach this path.

## Repair and review

The server now disconnects the refused link while leaving other links active. Networking accepted the Server repair in [the admission path](../../../game/server/authority/edges.rs).

## Verification

The recorded Windows server case `refused-admission-disconnects-only-that-link` passed (result digest prefix `1F96DB29`). The scope is one refused link and unaffected peers. The separate [Stage 1 host limits](../../plan/packages.md#dedicated-server-operation) still applied at closure.

## History

2026-12-31 — Networking accepted the source repair, and MAIN confirmed closure after the focused pass. The earlier register recorded the fix as unproved while that case was pending.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
