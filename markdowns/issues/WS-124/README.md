# WS-124 — Preserve patch bytes during capture

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

A text capture dropped two carriage returns from patch context. The validation patch was 312 bytes (C1C2668E). The damaged copy was 309 bytes (1202A78F). The time of the first TB67 refusal is unknown.

## Repair and review

Tooling changed the workflow guidance to write patch bytes directly, check the command's difference status, and replay the patch independently before reuse. Testing & Validation reviewed the procedure.

## Verification

The validator refused both damaged bytes and unexpected context without mutation. A byte-preserving capture passed forward application, inverse application and reapplication, recovering the exact original and postimage hashes. The team independently rehashed validator evidence D2EE914A. This closes workflow guidance only.

## History

- 2026-12-29 06:19:46.127 UTC — Independent verdict, 326.127 seconds after the second report.
- 2026-12-29 06:21:06 UTC — Recorded closed. No timing improvement was measured.
