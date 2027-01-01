# WS-224 — Windows worker started before process limits applied

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons & Experiences, with Daybreak

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The worker could start compiling a large module before operating-system limits applied. The original report raised memory and CPU limits.

## Repair and review

Addons & Experiences added Windows process confinement before the worker proceeds and cleanup when its owner closes. Daybreak accepted the initial source with process-count and run evidence outstanding. Daybreak later accepted the single-process correction on `job.rs` `14C45D0C` and `supervisor.rs` `888F9567`.

## Verification

Windows confinement proof `AB9D954F` and the measured CLI result `0BDEE576` / `817DF317` supported closure. The matching ordinary snapshot also recorded server 194/194 in `0A16D0F0` and worker CLI pass `3FC109E1`. The closure covers the Windows confinement. Separate CPU-cap and other-platform execution proof are Unknown.

## History

- 2026-12-31 — The process-count correction and registered cases followed the initial source review. MAIN approved closure after ordinary Windows verification.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
