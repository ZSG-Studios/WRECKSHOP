# WS-139 — Interrupted worker accounting preserves strict closure

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Worker Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The final reader sweep demanded a row for an independently proven exited worker fault at a tick where the interrupted-prefix rule forbade that row. This made the same exact event subject to contradictory rules.

## Repair and review

WW18 installed the narrow WW17 correction. It excludes only the independently joined exited fault at the exact sequence, worker incarnation and request. WH25 independently reviewed that predicate and rehashed all five installed postimages: 957437A9, AAE69FD8, FBF92405, C2408BA2 and B3D3CC0A.

## Verification

The installed import, eight focused sweep cases, direct trial-closure case and the strict refusal of the original clipped Full7 worker fragment all passed. Wrong sequence, request, ordinary fault and missing reply remain refusals. The check does not grant live D31 interruption credit.

## History

2026-12-29. Focused source release at 10:19:15.895 UTC, 483.521 seconds from the finding. Warden closed the installed reader scope at 10:21:25 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
