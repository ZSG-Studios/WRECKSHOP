# WS-238 — Consumer inventory omits two tracked sources

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing & Validation

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The positive build-consumer control would report two unlisted sources, `ancestry_fixture.lua` and `duplicate-experience-path.lua`.

## Repair and review

Testing & Validation registered one row per path, D457 and D458. Tooling & Builds independently accepted their unique IDs and exact path mapping in `consumers.json` at `8FA8C2BB` by source review, replacing an earlier approval without a byte pin.

## Verification

The ordinary `build-consumers/positive-control` run `DF13E3BF` passed. Warden checked result `61C0AE29` and 257 matching input pins. If the inventory or one of the registered paths changes, verify the affected registration and positive control before reusing the result.

## History

2026-12-31 — MAIN approved conditional closure on the recorded source review and matching ordinary result.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
