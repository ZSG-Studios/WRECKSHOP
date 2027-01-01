# Repair

[Overview](README.md)

2026-12-31 — The repair separates draining the confirmed portion of the queue from deciding whether the remaining unconfirmed backlog exceeds the permitted buffer.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `game/shared/networking/replication.rs` (`drain`) | Applied stream correction. Deliver confirmed records before applying the over-limit failure to unresolved records. | Verified file SHA-256 `1C6FCE35683325E2A406BE3836ABA822619D181FACE2BAEA2E598047CE7CE790`. Exact preimage is Unknown. |
| `tools/tests/suites/native-rust-client-inline/cases/confirmed-backlog-beyond-the-buffer-is-delivered.json` and `tools/tests/suites/native-rust-client-inline/cases/unconfirmed-backlog-beyond-the-buffer-fails-the-stream.json` | Register both sides of the backlog rule. | The two passing case identities are preserved in [Verification](verification.md). |
