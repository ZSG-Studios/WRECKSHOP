# WS-251 — Delayed Take or Release was refused after Move

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A reliable Take or Release arriving after a newer Move could be classified as stale. That could prevent a take or leave the item held. Networking confirmed the ordering issue by source review. The retained Stage One scripts did not reach it.

## Repair and review

Server separated reliable action ordering from Move ordering while retaining single application of each action. Networking and Daybreak also found that a separate per-tick input limit could still discard a reliable action. Server corrected that path and both reviewers accepted the follow-up by source review. Reviewed authority and edge inputs were `ED55DEBE` and `C5AFA4A0`.

## Verification

Warden recorded the delayed Take and Release behavior as verified with evidence `0A96D117`, `A9C30C75` and `DC711411`. The reviewed cases covered delayed Release, delayed Take and a replay with no second effect. Networking also accepted the separate reliable-action survival regression by reading. Recheck affected cases if ordering or input-limit behavior changes.

## History

- 2026-12-31. The initial authority repair was accepted by reading. Networking returned the separate input-limit defect, then accepted the revised input path. The issue remained unverified until Warden recorded the passing closure evidence that day.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
