# Repair

[Overview](README.md)

2026-12-31 — The Server repair changes the [trial Host update](../../../game/runtime/launch/gameplay.rs). A pending request allows another update. A supplier error or refusal after binding begins publishes the refusal and queues one error exit. The source logs the error before the update returns.

## Applied changes

Applied on the verified trial and ordinary server inputs. The trial repair at `game/runtime/launch/gameplay.rs` is pinned by the passing trial selection to `22612D4F576A4711C48881E43324D28341B51028283379C94BEB2C4DF912A17E`. The case body in `game/runtime/launch/cases/gameplay/server-refused-selection-ends-the-host.rs` is pinned to `4B3DA52467DD21345A5B8DA4A5CEC24636306CFE6F66364EFFFC7655DE41E94F`. The separate schema case pins `game/server/authority/protocol_diagnostics.rs` to `04B8BE5B76A66460587C95F71E29829EAEBA3B2C430B1605B04E7AE8E5EE0996`. The pre-fix source digests are Unknown.
