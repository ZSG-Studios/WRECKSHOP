# WS-130 — Verify startup with ordinary Windows process visibility

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Startup & Selection

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

ST48 passed 2 of 40 startup cases. Restricted process observation denied CIM access in 37 cases. The linked-package case separately reported access denied. The original failure receipt is 67FC97FE.

## Repair and review

The recovery used the approved ordinary Windows context, where CIM could observe the current and parent processes, and the restored ordinary EN61 image. The startup case inventory remained the same. Warden independently recorded the disposition and Runtime Packaging confirmed the original receipt.

## Verification

The same registered headless startup check passed 40/40, with 16 positive cases, 19 refusals, five controls, zero skips and exit 0 (22E2EE77). ST49 later passed 40/40 against the separate EN63 input (E583FFD6). Startup retention remained under WS-082.

## History

- 2026-12-29 09:20:06.007 UTC — Original ST48 launcher exited 1.
- 2026-12-29 09:22:00.904 UTC — Recovery run exited 0, 114.898 seconds after the original terminal failure.
- 2026-12-29 09:23:13 UTC — Warden recorded the scoped closure.
