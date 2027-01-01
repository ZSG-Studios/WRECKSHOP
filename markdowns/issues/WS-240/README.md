# WS-240 — Foundry verification uses an unbound byte helper

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing & Validation

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Foundry coordinator and process helper called `bytes` without importing it, so the registered Foundry path could fail before a valid verdict.

## Repair and review

Testing & Validation bound the missing helper and used a process route that avoided the problematic poller. Tooling & Builds accepted the source correction. The closure pinned `foundry.lua` at `2C0553A1` and `foundry_process.lua` at `35CAF2D8`. The original poller failure's cause is Unknown.

## Verification

All 13 registered Foundry cases were covered in the historical batch. Warden verified 19/19 non-diagnostic results, including three each for wheel chock, lever rig and interrupted export. MAIN and Engine reviewed later changes to launch reporting and unrelated registrations and accepted that those changes did not affect these cases. A future change to the Foundry helper or process route requires the affected registered proof again.

## History

2026-12-31 — MAIN approved closure after the batch and later-input scope review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
