# Repair

[Overview](README.md)

On 2026-12-31, Addons & Experiences changed the Host to consume worker diagnostic output through retirement and retain a bounded summary. The retained text covers at most the first 4 KiB. Additional bytes are counted. If the stream is unavailable, the Host records that outcome. Worker-side updates distinguish the operation that failed so an empty or generic message does not hide its cause.

## Applied source

The closure uses the Addons & Experiences repair recorded for these source snapshots. Identifiers are SHA-256 prefixes.

| Repo-relative path | Recorded repaired bytes | Change |
| --- | --- | --- |
| `game/runtime/supervisor.rs` | `888F9567` | Drain worker standard error and emit one bounded diagnostic on retirement. Report an unavailable stream explicitly. |
| `game/runtime/addon-worker/src/live.rs` | `0831DFC1` | Identify the failing operation when startup, input handling or exchange fails. |
| `game/runtime/addon-worker/src/live/trace.rs` | `A4A8CAEC` | Preserve the cause of a trace failure. |

Unknown: exact preimages and a separate script change attributable to this issue.
