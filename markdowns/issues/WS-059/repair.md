# Repair

[Overview](README.md)

**2026-12-29** The dedicated server factory excluded client window, rendering and audio initialization. Its locked dependency graph and actual same-image Host lifecycle were the two application-level witnesses.

## Patch and source record

**Historical checked inputs.** The dedicated startup factory is in `game/server/mod.rs`; the live project evidence was qualified on the EN48 Windows dedicated image `E91568D3` with its adjacent worker and the originally published PK34 inputs. Dependency checked the distinct dedicated and client feature graphs, and Release QA tied the project factory to actual Host/worker startup, commit and close. The disposition resolved an evidence gap, so no new script or code patch was required for that scope. Exact historical file-level before/after identities for the existing dedicated factory are Unknown.
