# Repair

[Overview](README.md)

2026-12-31 — The server now carries the expiry through the pending exchange, refuses a late response and clears its pending entry. The deadline is checked through the game Host. See the [upstream guide](../../upstreams.md) for the maintained engine change.

## Applied source

The applied upstream repair is recorded at revision `ba3ed5fd968660b4b315785ea6715fd308bfc8e7`, in `engine/lightyear/crates/connection/netcode/src/server.rs` and `engine/lightyear/crates/connection/netcode/src/token.rs`. The historical reviewed source prefixes were `3DD08966` and `6E31D0BC`. The pending state carries the expiry so the Host can refuse late responses and retire expired pending entries.

The applied Host coverage lives in `game/shared/networking/cases/connection/a_handshake_must_finish_before_its_ticket_expires.rs` and `game/shared/networking/cases/connection/an_expired_ticket_is_refused_and_a_live_one_is_answered.rs`, registered in `tools/tests/suites/native-rust-server/suite.json`. The integration also recorded Cargo dependency metadata changes in `Cargo.toml`, `game/Cargo.toml` and `Cargo.lock`. Exact historical before/after identities for those metadata files are Unknown.
