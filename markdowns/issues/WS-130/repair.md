# Repair

[Overview](README.md)

The recovery used the approved ordinary Windows context, where CIM could observe the current and parent processes, and the restored ordinary EN61 image. The startup case inventory remained the same. Warden independently recorded the disposition and Runtime Packaging confirmed the original receipt.

## Source changes

The recovery changed the execution context, not the startup script. The historical process observer was `tools/tests/startup.ps1:58`. Both receipts used the restored EN61 image identified by 6F62440B. There is no source postimage for the context remedy. The recovery verdict covers the same startup check with ordinary process visibility.

## History

- 2026-12-29 09:20:06.007 UTC — Original ST48 launcher exited 1.
- 2026-12-29 09:22:00.904 UTC — Recovery run exited 0, 114.898 seconds after the original terminal failure.
- 2026-12-29 09:23:13 UTC — Warden recorded the scoped closure.
