# WS-230 — Remove unused launch code from the server check

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The server configuration compiled declarations, imports, and other launch items it did not use. An early source check specifically confirmed an unused fixture-module declaration.

## Repair and review

Server removed dead declarations and limited shared launcher items and imports to the configurations that use them. Engine reviewed the eight-file correction (`1161740A`), which superseded `599689EF`, including the file-byte differences from line endings. Networking also accepted the source. MAIN kept the existing role-build logging route and chose the retained server upstream check as the proof.

## Verification

Engine recorded server upstream-check exit 0 for the server configuration with trial support, and MAIN accepted that scope. No warnings log is recorded for the plain server or plain client configurations. Known unused items remained in the trial client build. The exact digest of the accepted server log is unknown.

## History

- 2026-12-31 — Warden recorded scoped closure, subject to the changed runner continuing to work on its rerun. The closing record retains the unverified configuration limits.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
