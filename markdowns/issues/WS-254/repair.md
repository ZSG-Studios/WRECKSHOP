# Repair

[Overview](README.md)

2026-12-31 — MAIN expanded the repair from unjoined Host links to UDP endpoint address entries. The Host releases unjoined capacity, while the endpoint removes entries associated with links that have gone away.

## Applied source

The applied engine change in `engine/lightyear/crates/io/udp/src/endpoint.rs` is recorded at revision `b0daa9f131b920e4911b68dc6a0f239de5dcf95f` and reviewed source prefix `C576D8A8`. It removes an address entry on link retirement. The applied Host-side limit is in `game/server/sessions/unjoined.rs`, reviewed at `86109B8A`. The review also pinned `game/server/authority/edges.rs` at `C5AFA4A0` and `game/shared/networking/connection.rs` at `6F313572`.

The registered Host coverage includes `tools/tests/suites/native-rust-server/cases/a-closed-link-leaves-no-address-on-the-host.json` and the Rust companion `game/shared/networking/cases/connection/a_closed_link_leaves_no_address_on_the_host.rs`. Exact historical preimages for the game-side edits and the focused endpoint case’s separate source identity are Unknown.
