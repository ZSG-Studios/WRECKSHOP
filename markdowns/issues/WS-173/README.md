# WS-173 — Reject undeclared verification suites

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Verification could reach source handling for a suite outside the registry. Source review and partial proof left two independent questions open: whether an unknown suite was rejected, and whether the registered-source path still worked on the approved baseline.

## Repair and review

The registry and its controls were revised together. Engine Suites independently reviewed the source reader and checked that changing the baseline in the nested control resulted in zero dispatch. The ledger identifies the reviewed registry and control bytes as `E064F62C` and `5F39065D`.

## Verification

On 2026-12-30, Windows offline `verification-contract/unknown-suite` passed as selection 7 (`DDB7E557`), and `layout/registered-sources` passed as selection 5 (`2F156348`) in the separate registered-source run. Warden joined both results with the Engine Suites zero-dispatch check. The separate failed shared-companion run remains original evidence. Trigger for recheck: a change to the suite registry, source reader or baseline selection invalidates the affected control.

## History

- 2026-12-29 — The undeclared-suite finding was recorded.
- 2026-12-30 — Partial proof remained open until both refusal and registered-source success were joined. Warden recorded closure after the offline runs.
