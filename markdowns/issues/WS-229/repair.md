# Repair

[Overview](README.md)

On 2026-12-31, Server separated the unprepared worker response from the authorization verdict. The original owner keeps ownership and receives `Busy` when its move has no prepared worker reply. The decision-path regression uses the unprepared owner condition without requiring a live worker launch.

## Applied source

- `game/server/authority/edges.rs` is the production decision path. The recorded review base was `C5AFA4A0`. The repair assigns the unprepared owner's refusal to `Busy` while keeping ownership. The public closure record does not isolate the authority module's final hash from the shared save.
- `game/server/authority/cases/edges/unprepared_owner_is_told_busy.rs` changed from `51E35593` to `42BDBD02`. It now calls the real `decide` path and reads the refusal. With the earlier decision logic, that path returned `NotOwner`. The final case identity is the one joined to the passing server result.

Identifiers are SHA-256 prefixes. Unknown: a separate script change attributable to this issue.
