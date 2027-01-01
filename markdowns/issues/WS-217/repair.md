# Repair

[Overview](README.md)

2026-12-31 — The [Server correction](../../../game/server/authority/edges.rs) reclaims attempt slots when links close. The separate lifetime admission and distinct-player limits remain part of the [Stage 1 operation contract](../../plan/packages.md#dedicated-server-operation). Long-lived hosting needs separate design and qualification.

## Applied changes

Applied for closed-link slot reuse in `game/server/authority/edges.rs`. The closure recorded source identity `C5AFA4A0`; the ordinary 188-case selection recorded the corresponding full SHA-256 `C5AFA4A0FBF4FD58DD9CB9809EA693D93FB0616B4A3DBA4C8B9CC04601876ED4`. The associated [operation guidance](../../plan/packages.md#dedicated-server-operation) in `markdowns/plan/packages.md` was saved at `F4F605E68F520425D0D5C1AEC4836219CB92E69B5F4C841EC3CE63FC1432E000`. The exact pre-fix code and document digests are Unknown.
