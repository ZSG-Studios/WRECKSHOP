# WS-182 — Preserve Foundry export custody

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Rendering & UI

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Foundry export and ordinary P7 reader could accept incomplete custody. An early inventory omitted the installed prop and rig GLBs and their digest receipt. The GLB reader also accepted ambiguous JSON metadata. The initial 13-case run passed only nine cases, with interrupted export and wheel chock among the failures.

## Repair and review

The producer checks output after successful add-on teardown and creates a two-entry digest receipt for the full export selection. The reader checks the exact parsed GLB bytes against the digest and rejects duplicate keys, nonfinite numbers and invalid fixture references. The ordinary reader checks the original artifact bytes and staging. Addons & Experiences accepted the source review, and Test Infrastructure aligned the tool pins. The revised execution route avoids the failing process poller. Its root cause is Unknown.

## Verification

MAIN accepted BATCH-182 original `349CFD2B` and three non-diagnostic installed interrupted-export passes, plus three source wheel-chock passes. The closure readback matched 1,079 pins. The duplicate-key control covers plain and escaped top-level duplicates. Nested and sibling-object coverage remains Unknown. MAIN accepted the short BIN-header handling on source review. The later ordinary Foundry run passed 13/13 and joined the native result and both GLBs. ZIP notice and live evidence remain separate.

## History

2026-12-31 — Warden recorded closure after MAIN accepted the corrected route and repeated controls. The earlier 9/13 and superseded reader evidence remain historical. 2027-01-01 — The ordinary Foundry result corroborated the native and artifact custody join.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
