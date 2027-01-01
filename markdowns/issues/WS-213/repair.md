# Repair

[Overview](README.md)

2026-12-31 — Server and Shared completed the early-startup, failed provisioning, failed session-loading and partial-write cleanup paths. The repair removes only temporary files the failing step owns and retains the primary error with the cleanup outcome.

## Applied changes

Applied on the original ordinary Windows server scope. Reviewed repository paths and source SHA-256 values from that selection:

| Source | SHA-256 |
| --- | --- |
| `game/server/mod.rs` | `D8163F07CEA30A764C4660BC70FF0D53C9E35A04BB877DB8C1CDF781E9A14442` |
| `game/server/authority/issuer.rs` | `EB90759D7F65BE2A7CEDC94CD439BD4639A8F5BF201181B807334B7B3344A539` |
| `game/shared/networking/connection.rs` | `6F3135727BE861AA3D09368FBCD3ADF219FC63F2908FC2B55B491ED015C63397` |

Pre-fix digests are Unknown. The check did not execute the two source-reviewed top-level call sites described in [Review](review.md).
