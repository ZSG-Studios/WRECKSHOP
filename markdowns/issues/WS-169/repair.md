# Repair

[Overview](README.md)

2027-01-01 record. The ordinary paired startup supplies name metadata independently of admitted identities. The roster retains a profile for each player.

## Source changes

Applied source routes the typed startup profile through `game/main.rs` to `game/server/sessions/profiles.rs` and retains player-keyed name metadata. Native case `game/server/authority/cases/tests/different_player_admission_preserves_existing_owner.rs` at `34E17F0A` was verified with profile source `6831522F`. It requests the same name for different player IDs and checks preservation across the second admission. The exact old case and producer preimage pair is Unknown.

Checked source SHA-256 at the 2027-01-01 documentation readback. These identify the files read, separately from historical verification inputs.

- `game/main.rs` · `757A40734C821C1FA7CFBB50ACDE33B8C794F551E472FA15AE2108CC67107370`

- `game/server/sessions/profiles.rs` · `6831522F6238020A0D24AAF96BDBD3BEAEB6091FA77941CA5629B156F1EC7426`

- `game/server/authority/cases/tests/different_player_admission_preserves_existing_owner.rs` · `34E17F0A277688F5DD65667DF2DAC97C30E90D12D13534A9387C660CB9DC6B96`
