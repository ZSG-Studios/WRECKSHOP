# WS-064 — Preserve the selected Cargo build directory

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The selected trial test runner lost its build-directory override when entering the workspace. Selected client roles could therefore lose reuse of compiled dependencies.

## Repair and review

Retain the Cargo build-directory override across workspace entry and select the role-correct per-unit test image. Validation reviewed the build-path and artifact controls before the changed-role runs.

[Repair](repair.md) · [Review](review.md)

## Verification

Both selected client roles passed 25/25, with 524 fresh and one dirty Cargo artifact apiece. The original runs establish cache reuse. A performance ratio across the different earlier cache states is Unknown.

[Verification](verification.md)

## History

Opened on 2026-12-29 after the cache-placement finding. The corrected runner was installed before the new selected-role runs. Closed at 02:39:53 UTC for the observed cache reuse and exact role results.
