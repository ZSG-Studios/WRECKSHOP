# Repair

[Overview](README.md)

2026-12-31 — The worker maps an invalid reply to a fault for the originating guest so unrelated guests can continue through the same worker loop.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `game/runtime/addon-worker/src/live.rs` | Applied worker correction scopes the fault to the affected guest, keeping unrelated guests running. | W1 author save `9A5112E37397F1E98B504B9E6DE81F1C66815B18BC1A13FD74E21BF8F25B87CE`. The later passing selection pinned `0831DFC1A7D09C1C0581319D2903E08900748B7D0775EA08196397412C4B9D02`. The exact pre-repair identity is Unknown. |
| `game/runtime/addon-worker/src/cases/live/a_guest_with_a_wrong_reply_identity_faults_alone.rs` and `tools/tests/suites/native-rust-worker-check/cases/a-guest-with-a-wrong-reply-identity-faults-alone.json` | Regression and registration exercise fault isolation on the worker loop. | Author's saved Rust case SHA-256 `C2B6F07D51801BD2E85FBF1394EBEAF81C289C2725DA38D8F319F7DF5C9F88AC`. |
