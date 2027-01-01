# WS-060 — Repair the selected client compilation

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Shared and Engine

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The selected client build failed with 28 errors in the shared trial module. The ordinary client had succeeded separately. A local Copy variant import shadowed the Rust Copy trait.

## Repair and review

Shared removed the variant import and qualified four uses as CopyKind::Copy in `game/shared/trial/timeline.rs`. The exact source was `E4196517`. Engine rebuilt the selected client once on the corrected input.

## Verification

EN52's selected build exited zero. Independent readback matched the source and original compile log, with 114 other inputs stable and the ordinary image intact. The repair took 96.566 seconds end to end. The retained log had 171 warnings. Selected runtime and server acceptance were separate, as was the earlier [WS-050](../WS-050/README.md) workflow.

## History

2026-12-29 02:01 UTC. Original compile failure recorded. 2026-12-29 02:04 UTC. Closed at selected client compilation scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
