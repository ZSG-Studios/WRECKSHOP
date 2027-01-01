# WS-218 — Distinguish setup Take from movement outcomes

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Shared

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The trial projection assumed the setup Take carried a positive request ID. The Host uses zero for setup, so genuine results were refused while older fixtures with a positive setup ID hid the mismatch.

## Repair and review

The [trial projection](../../../tools/pipeline/domains/gameplay/trial/projection.lua) requires zero for setup Take and a positive ID for movement outcomes. The fixtures now use the genuine startup value. Client accepted the source review (digest prefix `7E63BB68`).

## Verification

Testing & Validation recorded four passing `gameplay-trial-sources` controls in BATCH-G1. The zero and impaired profiles each refuse a nonzero setup ID and a zero movement ID. These are registered fixture results. Original live evidence for [WS-067](../WS-067/README.md) and [WS-077](../WS-077/README.md) remains separate.

## History

2026-12-31 — Client review and all four recorded selector passes supported closure of the projection correction.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
