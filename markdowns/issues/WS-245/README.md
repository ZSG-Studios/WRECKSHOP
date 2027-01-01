# WS-245 — Notices omit changed upstream files

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Seventeen patched Bevy, Lightyear and Replicon files lacked the modification marker used elsewhere. The project needed to decide how to record those changes.

## Repair and review

MAIN recorded the project's interpretation that the MIT option permits the changed-file list in the [third-party notices](../../../THIRD-PARTY-NOTICES.md) without individual markers. The decision applied to that option only. The record says relying on Apache-2.0 for these files would require the markers. Rendering completed the notice and Engine accepted it.

## Verification

Engine matched the completed list at `8FFE7DAB108090DF7049A390E764526AF81B7B63A773E5AE6A25A6B41B1E094D`. Later notice versions were tracked separately. Engine accepted `92D90136`, which included the additional Lightyear token and UDP endpoint files for [WS-253](../WS-253/README.md) and [WS-254](../WS-254/README.md). Review the affected notice text again if the changed-file list or license basis changes.

## History

- 2026-12-31. MAIN's documented decision and Engine's review closed the issue. An intermediate `199090E1` version awaited its own review. The later accepted text preserved the closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
