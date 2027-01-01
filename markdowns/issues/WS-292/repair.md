# Repair

[Overview](README.md)

## 2027-01-01 · Source change

World and Physics integrated the extraction in the working tree based on `eb71d7399093866ad031a41db1519c8a158bf0cc`. The [wire parent](../../../game/shared/diagnostics/wire.rs) now contains the three test-only helpers `assert_committed_peer_row`, `assert_ambiguous_peer_row`, and `assert_original_script_row` in the existing modules. Each original role-specific file keeps its test declaration and invokes its corresponding helper. Compiled production wire code, registration, role features, and case names were outside the change.

The shared bodies retain both `u64::MAX` peer identifiers, the exact identity-free ambiguous row, and the script record with sequence 9, `u64::MAX` host process, and the byte-for-byte digest and newline expectations. The two peer assertions stay in the peer wire test module. The script assertion stays under `cfg(all(test, windows, debug_assertions))`.

## Checked source identities

The parent [game/shared/diagnostics/wire.rs](../../../game/shared/diagnostics/wire.rs) changed from SHA-256 `372EF1CDCEA6C81720071D51043D9AA6E09794A70CF0A74297635C1F774CA402` to `AC471DDECE5442FD960CEBCCCF64AB2760509CA7D30A9E115EE1D5B00E16C136`.

Both role files in each row have the listed before and after SHA-256.

| Role-specific files | Before | Installed postimage |
| --- | --- | --- |
| [Client ambiguous peer](../../../game/shared/diagnostics/cases/wire/ambiguous_game_peer_row_contains_no_inferred_identity.rs) and [server ambiguous peer](../../../game/shared/diagnostics/cases/wire/server/ambiguous_game_peer_row_contains_no_inferred_identity.rs) | `D69146B6ED9F7D08AB83E236E822B0349935E26C249F09B4ADEDAA51E49E5E82` | `34FB5E131378023C799F6A26AF374155E626212C90784729CFB56B89BFB0DCFD` |
| [Client committed peer](../../../game/shared/diagnostics/cases/wire/committed_game_peer_row_preserves_full_width_identity.rs) and [server committed peer](../../../game/shared/diagnostics/cases/wire/server/committed_game_peer_row_preserves_full_width_identity.rs) | `A3BCAC0EC746358199D0AF22C2FDD5E6244DEC99A7F5F8CAAC2FEFE2B7ADCAB4` | `58A5783A54DDADB87F1B314B8CD29F83A4249F42C37AB7239F2AF15F43D85F76` |
| [Client script load](../../../game/shared/diagnostics/cases/wire/original_script_row_retains_host_digest_and_record_sequence.rs) and [server script load](../../../game/shared/diagnostics/cases/wire/server/original_script_row_retains_host_digest_and_record_sequence.rs) | `86BF504BB04D09A3BB6734C1D470363B4D341E126AE6FD0CFE51E9CA3B88CFD9` | `40CE2140DBC7123AA6840DFD342AFD8322FEEDA97840A629056E7ADB496DE4BC` |
