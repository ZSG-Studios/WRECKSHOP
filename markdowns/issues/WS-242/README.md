# WS-242 — Foundry tool digests were checked too late

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Rendering & UI

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Foundry accepted Blender and its bundled Python without comparing both executable digests to reviewed inputs before starting. Recording the Blender digest afterwards did not establish what was admitted.

## Repair and review

Rendering & UI checked both executable digests before launch and registered the focused refusal. Daybreak accepted `foundry_process.lua` (`35CAF2D8`) and the process helper (`F949A617`) by source review. The scoped check covered those two executables. Environment inheritance was tracked separately.

## Verification

`rendering-foundry/refusal-tool-pin` passed in `426E984B` (result `C9BCC126`). MAIN and Engine accepted that subsequent unrelated launch reporting and registration edits did not affect the case. This result verifies the executable-pin refusal. Native wait and poller failure behavior were outside the result. Recheck the refusal if the tool selection or reviewed digest changes.

## History

2026-12-31 — Earlier proof `E44429A8` was insufficient once the process helper changed. MAIN deferred closure until the replacement run above and Daybreak's review of the final helper.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
