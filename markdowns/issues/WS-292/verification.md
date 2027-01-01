# Verification

[Overview](README.md)

## 2027-01-01 · Focused proof pending

No build or test ran during the source extraction or canonical intake. The original issue is duplication in source, so there is no failing executable receipt for this change.

After J05 independent review and MAIN's exact Windows release, use the existing Xmake offline registered checks listed below. The [client registry](../../../tools/tests/suites/native-rust-client/suite.json) and [server registry](../../../tools/tests/suites/native-rust-server/suite.json) are the selection sources.

- `native-rust-client/ambiguous-game-peer-row-contains-no-inferred-identity`
- `native-rust-client/committed-game-peer-row-preserves-full-width-identity`
- `native-rust-client/original-script-row-retains-host-digest-and-record-sequence`
- `native-rust-server/ambiguous-game-peer-row-contains-no-inferred-identity`
- `native-rust-server/committed-game-peer-row-preserves-full-width-identity`
- `native-rust-server/original-script-row-retains-host-digest-and-record-sequence`

Require an original passing result for each role-specific leaf and existing fully qualified filter, on the reviewed parent and leaf hashes. Both role suites must exercise full-width peer serialization, the ambiguous row without identity, and the Windows debug script row with the original host process, record sequence, and digest. Record the original receipt and independent checkoff before closure.
