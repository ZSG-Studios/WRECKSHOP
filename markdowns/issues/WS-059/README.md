# WS-059 — Verify the dedicated server is headless at the application layer

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Server, with Dependency and Release QA review

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The dedicated Windows dependency graph excluded client facilities, but that source and graph evidence alone did not show that the same dedicated image could complete the application lifecycle.

## Repair and review

Dependency review matched the dedicated project graph to the EN48 image and retained the separate graphical client control. Release QA joined the actual PK34 Host lifecycle to the dedicated factory and excluded application sources. The review found no missing initializer requiring another repair.

## Verification

The 799-row dedicated graph had zero forbidden packages; the 2,071-row client comparison detected nine. Release QA matched the dedicated image `E91568D3` to the original Host evidence, including worker response, committed movement and zero exits for Host and worker. The authority footer closed 12,661 of 12,661 rows with zero drops. This verifies the project and application scope; OS-wide facility measurement and deferred device-free qualification remained separate.

## History

2026-12-29 02:12 UTC. Closed for the matched EN48/PK34 scope. Later role images require their own evidence.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
