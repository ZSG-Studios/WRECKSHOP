# WS-167 — Repair process waiting for launch-input snapshots

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Startup & Selection and Workflow Tooling, with Tooling & Builds review and MAIN admission

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The Windows launch-input snapshot stopped when Xmake reported a poller wait failure. Verification, staging, identity, capture and live operations remained unstarted. The retained output does not identify the exact failing subprocess.

## Repair and review

The owners corrected process waiting and reaping while retaining failure propagation. Diagnostic snapshot and verification passed, followed by independent verification of the capture for the reviewed revision.

## Verification

The ordinary Windows snapshot and verify operations both exited 0. Their result digest prefixes were `F211CEB9` and `9F529F87`. Warden rehashed both results, launcher records and four streams. Workflow Tooling and Startup checked the terminal associations and 505 source rows `EE35FC36`. Closure covers these historical snapshot and verify operations. Publication and live qualification stayed separate.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-29 — The original poller failure stopped the dependent operations. Diagnostic evidence was retained.
- 2026-12-30 — Warden recorded ordinary closure at 19:30 UTC.
