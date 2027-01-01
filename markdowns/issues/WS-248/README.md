# WS-248 — Detached worktrees lacked a verified disposition

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The audit found 25 detached worktree registrations and free space below the 289 GiB verification threshold. Some history needed to be preserved, so cleanup required ownership and disposition checks.

## Repair and review

Tooling & Builds checked ownership, retained required histories and removed approved clean copies without forcing removal. Nineteen removals were verified across the recorded batches. The project owner explicitly retained six copies as historical records outside development, builds, tests and cleanup. Only the primary checkout remained current.

## Verification

Independent readback matched seven registrations, comprising primary and all six retained copies, and found no protected root in the current reservations. The final free-space observation exceeded the historical verification threshold and the applicable carrier floor. Each future admission still needs its own capacity and ownership check.

## History

- 2026-12-31. An approved sweep removed 33 of 36 listed compiler cache folders and eight old copies. Three active cache folders were deferred. The cause of an earlier unrelated space gain is Unknown.
- 2027-01-01. One attempted batch made zero removal starts. Subsequent closed batches added three, three and five verified removals. Warden closed after reconciling the 19 removals, six explicit retentions and the independent roster check.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
