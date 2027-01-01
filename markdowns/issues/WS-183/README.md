# WS-183 — Preserve ordinary verification terminal custody

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The ordinary verification wrapper could lose terminal custody if stderr failed to open after stdout. Release binding and changed producer identities also required reconciliation.

## Repair and review

The repair preserves the first error and closes already-open streams when setup fails. The isolated refusal exercised stderr-open failure after stdout opened, with zero child starts and matching partition and aggregate custody. A separate inert child exercised normal drain and contradictory completion refusal. The old wrapper was retired. Workflow Tooling reviewed the successor's release and terminal readback, and the installed Codex carrier `12EBD942` was independently rebound by the carrier reviewer.

## Verification

The six-arm carrier proof retained 23 originals. Ordinary Windows retirement-history verification passed 1/1 with signed native and wrapper zero, original streams drained and the owned job released. Terminal `48FA5DC4` and master `ACDF1091` join the standalone result. Separate launch-entry and launch-fixture controls retain their own scope. Ordinary Foundry passed 13/13 with native result, installed receipt and both GLBs joined. FullDisplay receipts remain with their respective issues.

## History

2026-12-31 — Isolated capture and earlier partition results established partial proof. 2027-01-01 — Warden closed the issue on the replacement carrier and original ordinary results. Retired-wrapper results retain their historical scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
