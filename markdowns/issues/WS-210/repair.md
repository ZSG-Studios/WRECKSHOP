# Repair

[Overview](README.md)

2026-12-31 — The Server repair handles a refused admission by ending the affected link. This keeps the joining client from waiting and leaves existing peers connected. The reviewed implementation is in [the server admission path](../../../game/server/authority/edges.rs).

## Applied changes

Applied for the closed Windows server scope. The fix is in `game/server/authority/edges.rs` ([source](../../../game/server/authority/edges.rs)). The later ordinary 188-case server selection also recorded the focused case on source SHA-256 `C5AFA4A0FBF4FD58DD9CB9809EA693D93FB0616B4A3DBA4C8B9CC04601876ED4`. This identifies corroborating source bytes. The exact pre-fix digest and source digest for the original `1F96DB29` leaf are Unknown.
