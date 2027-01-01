# WS-231 — Exercise real behavior in server regression tests

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

Several server regressions could miss the behavior they named. In particular, the H11 timing-origin case refused an invalid duration before reaching the outstanding-tick check.

## Repair and review

Four tests were revised to exercise control adoption and disposal, result retention under backpressure, unchanged canonical observations under projection, and ordinary-mode display setup. Networking accepted the four repairs but returned the timing case (`DC85B6D6`) because changing its comment left the old assertion path intact. The replacement (`7DE1E3C5`) separately checks invalid duration and then exercises outstanding work with an otherwise eligible start. The selector and updated expected refusal remained pinned in discovery. Networking accepted the replacement.

## Verification

The non-diagnostic server suite (`0A16D0F0`, 194/194) passed on the accepted snapshot. The timing regression reaches the outstanding-tick refusal and would fail if that check were removed. This was a regression-test repair. The closing record reports no product behavior change for it.

## History

- 2026-12-31 — The new timing input superseded the comment-only change. Warden recorded closure after the server suite and matching input check.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
