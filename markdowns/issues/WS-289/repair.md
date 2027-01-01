# Repair

[Overview](README.md)

2027-01-01 · Applied the consolidation against `eb71d7399093866ad031a41db1519c8a158bf0cc`. The edited [test coordinator](../../../game/runtime/bindings/live/tests.rs) changed from SHA-256 `0D0B47C67C5B3F4D8393808660069E3CCA535237D062F3423EBA6A6B87F60BDD` to `FC635764FC3B98B821CEF2E607401D76EE21EEAD719C50AAEA32D3C1AB9FD259`.

The table applies to each file of that name in both `game/runtime/bindings/live/cases/tests/wreckshop/` and `game/runtime/bindings/live/cases/tests/wreckshop-worker/`. Each row identifies two edited files with the same SHA-256 prefixes before and after the change.

| File | Before → after |
| --- | --- |
| `correlation_and_expiry.rs` | `3D86A78E` → `9C09F82B` |
| `invalid_frames.rs` | `B93B46AE` → `D26DF942` |
| `movement_session_stream_boundaries.rs` | `6ECBBE64` → `2661B669` |
| `session_order.rs` | `D3134A66` → `2D5659DA` |
| `split_and_join.rs` | `264990BD` → `516783A0` |
| `wire_vectors.rs` | `7F5860F0` → `15FB6B89` |

The six helpers carry the original bodies under `check_<case>` names. Each corresponding leaf still declares the same `#[test]` function, whose body calls its helper directly. The coordinator still includes each physical test using the package name. Both `movement_session_vectors.rs` files retain their original content at `F8E7B7E7`. An extra helper there would add a call to a short test already expressed using shared fixture functions.
