# Repair

[Overview](README.md)

On 2026-12-31, Server changed issuer finalization to report the original stop cause, while retaining a second cleanup failure if one occurs. The caller passes through that result. The FullDisplay scheduler logs the cause of a refused step and latches the failure so adjacent visits do not repeat it.

## Applied source

The server verification record identifies these repaired source snapshots. Identifiers are SHA-256 prefixes.

| Repo-relative path | Recorded repaired bytes | Change |
| --- | --- | --- |
| `game/server/authority/issuer.rs` | `EB90759D` | Preserve the original stop cause and report a secondary cleanup failure with it. This supersedes `40BE1080`, which could lose the second cause. |
| `game/server/sessions/presentation.rs` | `F2819D05` | Report and latch a refused display step. |
| `game/server/live/mod.rs` | `31D5E396` | Propagate the stop result at the call site. |
| `game/server/authority/cases/issuer/stopped_issuer_reports_refused_cleanup.rs` | `9FF667D5` | Check the paired failure. |

Unknown: exact preimages for presentation and live, and a separate script change attributable to this issue.
