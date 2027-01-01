# WS-108 — Register six ordinary Full layout sources

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure, Engine Suites and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The composed ordinary Full layout inventory omitted six required sources.

## Repair and review

Test Infrastructure added the server's ordinary Full and display handoff modules, plus the runtime's owned fixture, ordinary Full fixture, fixture I/O owner and startup modules. The initial inventory grew from 166 to 172 file entries. Engine Suites independently verified each addition and its exact missing-path diagnostic.

## Verification

Ordinary Windows batch D104-115R, master `C571E5DC`, exited 0 at both boundaries. Selection 2 bound inventory `4DD92F7E` and confirmed each of the six paths exists and is registered once. The earlier per-file omission controls remain evidence for their reviewed inputs.

## History

- 2026-12-29. TI81 and ES58 established the six entries and individual omission checks.
- 2026-12-30. Warden closed the inventory issue on selection 2.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
