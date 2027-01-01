# Repair

[Overview](README.md)

SV72 used the current insert_non_send and remove_non_send APIs. DB124 losslessly widened the count in the then-reviewed code (24CB9ECB to FED75D00). The later generation decisions in WS-121 and WS-122 have their own scope.

## Source changes

These checked historical source changes were applied ahead of EN60 on base 514206316272f87f36adf7be711e82b1d9e206b3.

- `game/server/live/ordinary_full.rs` — 090DC61A → 5313983F.
- `game/server/live/mod.rs` — AE5F8C20 → C4B27359. Across the two server files, SV72 replaced four obsolete non-send resource method calls with `insert_non_send` and `remove_non_send`, preserving non-send ownership.
- `game/server/authority/contact_denial_slots.rs` — 24CB9ECB → FED75D00. DB124 used a lossless widening conversion for that historical comparison. The subsequent admission identity correction is in [WS-121](../WS-121/README.md).

## History

- 2026-12-29 09:01:04.932 UTC — EN59 failed before tests executed.
- 2026-12-29 09:03:25 UTC — EN60 passed; elapsed to focused result was 140.061 seconds.
- 2026-12-29 09:10:19 UTC — Recorded closed for the compilation defect.
