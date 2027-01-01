# Repair

[Overview](README.md)

2026-12-31. Engine followed the upstream-suite retirement in `75ac6fe2`. It documented `passive_timing_tests`, `passive_clock_tests` and `writer_without_priority_still_conflicts` as tests of the patched upstream crates rather than part of routine product dispatch.

## Applied files and references

- `markdowns/upstreams.md` documents which tests stay upstream-only; reviewed after-file `0F3E710562FE590A3C0C96A93BBC9D6EA3747C2B92C7C9F6DFE1066A2FA9FEBB`. The delivery decision is recorded in `markdowns/plan/delivery.md` and commit `75ac6fe24845aa219565317ec1e8922078b32012`.
- The affected test definitions are in `engine/lightyear/crates/connection/netcode/src/server.rs`, `engine/lightyear/crates/connection/netcode/src/server_plugin.rs`, and `engine/bevy_replicon/src/server/replication_query.rs`. The disposition is applied as a documentation and dispatch decision. No new registry row or test body edit was needed. The upstream guide's immediate pre-edit digest is Unknown.
