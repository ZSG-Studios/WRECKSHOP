# WS-283 — Restrict the FullDisplay input module to its used export

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Rendering & UI

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The FullDisplay input producer exported two helpers used only within the module. Both the gameplay caller and the registered fixture call `record`. Exporting `build` and `write` added unused entry points to the public module surface.

## Repair and review

On baseline `eb71d739`, the owner changed only the declarations of `build` and `write` to local functions. The installed [producer](../../../tools/pipeline/domains/rendering/full_display_input.lua) is `9C237FBCC8B7`, replacing `A0F70D0E2EA2`. `record` remains the public entry point. Reversing only those two declarations reproduces the original file bytes. J20 independently approved the installed change.

## Verification

B16-F283 passed both offline Windows x64 cases in run `0505EFBF-17DD-48E2-887B-07FF2CC19ADE`. The gameplay fixture verified the file and digest receipt, preserved the projected evidence, and passed all ten refusal controls. The layout check retained the FullDisplay producer in the live-route input inventory. Both selection records pinned the reviewed producer. [Verification](verification.md) records the original result digests.

## History

- 2027-01-01 · C22 audited the renderer routes and identified the two unused exports. C24 integrated the two declaration changes. The i32 assignment recorded the change for independent review.

- 2027-01-01 · J20 completed independent source review. B16-F283 passed both offline checks and QA Release recorded the results.

- 2027-01-01 · Warden matched the original 2/2 offline results, leaf records and current source pins. MAIN authorized closure of the module cleanup.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
