# WS-116 — Declare the stored-slot event variant

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server, Release QA and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The composed stored-slot producer and recorder referenced an event variant with no declaration.

## Repair and review

Server supplied the missing shared enum variant while preserving the selection and producer conditions. Release QA independently verified the exact source correction 119.865 seconds after discovery.

## Verification

The ordinary Windows x64 D97-B server producer and supervisor exited 0. Release QA and the owner corroborated that the published server included the exact declaration in its server-feature build. The readback matched result `09AE8FC4` and source snapshots `01FACA54`. Selected live ContactDenial emission remains separate.

## History

- 2026-12-29. Server and Release QA reviewed the declaration correction.
- 2026-12-30. Warden recorded the compiled closure at handback.
- 2026-12-31. Warden reconciled the archived disposition.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
