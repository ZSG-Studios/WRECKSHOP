# Repair

[Overview](README.md)

2027-01-01 record. The Host submits a single verdict between updates. The persisted-application reader runs after the recorder and fixture-data drain.

## Source changes

Installed source submits the verdict between updates in `game/server/live/ordinary_full.rs`, drains the fixture result on exit in `game/runtime/launch/ordinary_full_startup.rs`, and compares the retained application and pinned original bytes in `tools/pipeline/domains/gameplay/session/viewer_review.lua`. Exact historical preimages are Unknown. The source work is applied; the post-drain live proof remains open.

Checked source SHA-256 at the 2027-01-01 documentation readback. These identify the files read, separately from historical verification inputs.

- `game/server/live/ordinary_full.rs` · `5313983F74659DE139F84E6F594F61421E11BEED0F36CB3BFB56BE1F8C8BE000`

- `game/runtime/launch/ordinary_full_startup.rs` · `CAB41F15AB57E9CD8A93EF1FCA0EE52C33E6AD1B17368C261EAFADD0443B1219`

- `tools/pipeline/domains/gameplay/session/viewer_review.lua` · `AA796DFE1F5944314FFE63CF3913805B55E7FAFE52D72364798432779AEAC34F`
