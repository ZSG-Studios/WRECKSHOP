# WS-229 — Report busy for an owner whose move was deferred

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The authority path could report `NotOwner` to the actual owner when the move had not reached the worker. This confused a deferred move with loss of ownership.

## Repair and review

The authority decision now returns `Busy` for an unprepared move from the owner. Networking accepted the product change and returned the first case (`51E35593`) because it exercised a helper and missed the decision path. The replacement case `unprepared-owner-is-told-busy` (`42BDBD02`) runs the actual authority decision. Networking accepted the replacement.

## Verification

The non-diagnostic server suite (`0A16D0F0`, 194/194) passed after the replacement case was installed. The case proves the real decision reports `Busy` for this condition. The suite’s recorded source pins matched disk at closure.

## History

- 2026-12-31 — The real decision-path regression replaced the helper-only test. Warden recorded closure from the later server result.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
