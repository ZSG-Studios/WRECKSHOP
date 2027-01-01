# Repair

[Overview](README.md)

2026-12-31 — MAIN chose removal as soon as the Host loads the credential. Server and Shared were assigned the Rust implementation. The closure packet identifies the final connection source as `6F313572`. The change applies to the current session after load.

## Applied source

The applied Rust change is in [game/shared/networking/connection.rs](../../../game/shared/networking/connection.rs), reviewed at SHA-256 prefix `6F313572`. The Host removes the provisioned credential once its load succeeds. This places cleanup at the point that confirms the file is no longer needed for startup.

The regression source is [game/shared/networking/cases/connection/loaded_session_removes_key_file.rs](../../../game/shared/networking/cases/connection/loaded_session_removes_key_file.rs), registered in [tools/tests/suites/native-rust-server/suite.json](../../../tools/tests/suites/native-rust-server/suite.json). The exact preimage of the applied connection source and the case’s historical digest are Unknown.
