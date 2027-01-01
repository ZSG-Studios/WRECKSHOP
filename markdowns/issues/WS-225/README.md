# WS-225 — Module selection accepted a linked export

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Module selection did not check the file type before opening an export. A linked export could refer to files from another build.

## Repair and review

Daybreak added file-type validation and refusal of linked exports. Networking accepted `selection.rs` `EA4BCCFC` after the earlier source-only correction.

## Verification

The ordinary Windows client-inline run `53C85068-0734-4D98-8730-406F7950E149` passed 64/64, including `a-linked-export-is-refused`, case `D83BA757`. The closure review checked 258 input pins. The interval between file check and open, and hard links, were outside the verified scope.

## History

- 2026-12-31 — MAIN approved closure when the Windows refusal regression passed on the reviewed inputs.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
