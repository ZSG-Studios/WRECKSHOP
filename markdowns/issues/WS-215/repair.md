# Repair

[Overview](README.md)

2026-12-31 — The Server correction assigns peer-local accounting, bounds sustained excess and preserves reliable Take and Release actions when input is dropped. The revised [admission path](../../../game/server/authority/edges.rs) accommodates temporary stalls observed during the returned review.

## Applied changes

Applied on the post-save ordinary proof inputs. The original 188-case selection pinned `game/server/authority/edges.rs` to `C5AFA4A0FBF4FD58DD9CB9809EA693D93FB0616B4A3DBA4C8B9CC04601876ED4`. The subsequent 194-case selection used `3558703A7F88D861E8F8305910C0335BD9ABD04D711000A54CACF5815FF429AD`. The later selection supplies closure; the earlier source identity explains why its pass did not carry forward. The pre-fix digest is Unknown.
