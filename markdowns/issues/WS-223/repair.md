# Repair

[Overview](README.md)

2027-01-01 — The repair applies the reviewed exchange limits at the start of live work and coordinates admission with the Host's silence deadline. The temporary initial allowance remained a separate measurement question until the later review. Date correction: the earlier December 31 repair attribution described the reviewed proposal; the retained closure proof records the part-two save at 02:28:18 UTC on January 1.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `game/runtime/addon-worker/src/guest.rs`, `game/runtime/addon-worker/src/live.rs` and `game/runtime/supervisor.rs` | Applied changes bind limits from the first exchange and align admission with the shutdown budget. The first implementation retained an interim allowance until the measurement decision. | The earlier approved `guest.rs` identity `F16C9334` preceded the measured revision `A9962D06`. Part one also recorded `live.rs` `0831DFC1` and `supervisor.rs` `888F9567`. Exact pre-repair identities and the complete final file set are Unknown. |
| `tools/tests/suites/native-rust-worker-check/cases/the-host-limits-bound-each-exchange.json`, `tools/tests/suites/native-rust-worker-check/cases/c5-a-warm-call-gets-the-gameplay-fuel-only.json` and `tools/tests/suites/native-rust-server/cases/a-load-that-outlasts-the-silence-limit-is-refused.json` | Registered controls bind the exchange, warm-call and silence-limit behavior. | The measured closure is identified in [Verification](verification.md). The measurement runner is outside the public repair record. |
