# WS-168 — Validate persisted upstream Cargo receipts before reuse

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine Suites and Tooling & Builds, with Test Infrastructure review

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Matching source inputs could make a stored upstream-check receipt look current even after its Cargo logs changed. A later review also found that matching the Cargo path alone could accept changed executable bytes. The first ordinary attempt hit a separate unknown-subject refusal before Cargo started.

## Repair and review

The producer and reader bind the exact command, Cargo executable digest, exit code and both output streams. The native history inventory now lists the four actual subjects, so claim, publication and later validation use the same registrations. The focused regression exercises all four subjects and rejects unregistered values.

## Verification

The focused control `5C6ACA38` passed all 24 observations, including changed stdout, stderr or executable, wrong arguments and nonzero exit. Four ordinary Windows receipts then matched independently (workspace `97A4FD38`, client `E94D3926`, server `839E61B9`, development `460A75AE`). Each recorded Cargo exit 0 and 14,874 inputs on collector `70A1B713`. MAIN and Voice matched the plan maps and Cargo arguments. Subsequent discovery collector edits require their own input comparison.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-29 — The persisted log validation gap was reported.
- 2026-12-30 — The unknown-subject refusal was preserved, inventory and controls were corrected, and Warden closed the issue at 18:36 UTC on the four ordinary receipts.
