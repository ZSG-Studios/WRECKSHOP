# WS-193 — Shorten launch pin fixture paths

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Startup & Selection

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Windows refused creation of the nested synthetic stage directory in `launch-pins/changed-tick-rate` before the fixture could evaluate the changed value. The original run recorded 0/20 launch pin cases and did not start preflight.

## Repair and review

Startup & Selection shortened the isolated synthetic stage root in `pins_cases.lua` while keeping the canonical internal layout and pin checks. Packaging reviewed fixture `4EFA7FB8` against the unchanged 20-case suite and measured the longest ordinary path at 220 characters.

## Verification

Run `C6109A9E-07C8-49C2-8B59-841F9CCFA1FD` passed 20/20 launch pin cases with native exit 0, including `changed-tick-rate` and `stage-final-recheck-refusal`. Master `4146BFE9`, selection `FE089BBC`. Packaging independently verified 13 stage roots, 224 stage/source rows and 42 role rows. Preflight separately passed 33/33.

## History

- 2026-12-30. Preserved the original failure `1D4FCB1F-5DC4-42C2-8E31-9228BF307F60` and its master `BFDA9656`. Warden closed the fixture finding at 16:42 UTC.
