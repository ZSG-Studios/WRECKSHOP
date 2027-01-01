# Review

[Overview](README.md)

## 2027-01-01 · Source diagnosis

The [recovery coordinator](../../../tools/pipeline/domains/scheduling/coordinator.lua) forwards an optional key to the [delivery resolver](../../../tools/pipeline/domains/scheduling/delivery.lua). The original resolver considers only active envelopes for a bare lookup. Explicit prefixes also match historical envelopes and can refuse a released prior scope. The [bundle fixture](../../../tools/tests/suites/workflow-scheduling/cases/dispatch-bundle.lua) records this difference. A live replay of a bare wake was not observed in the retained delivery history.

## 2027-01-01 · Independent integration review

QA Evidence approved the installed delivery and fixture at the SHA-256 values in [Repair](repair.md). The reviewed lookup and key construction use the complete history for the target thread. Ambiguous bare or keyed lookups refuse, a retired-only match returns missing, and a unique current key resolves active slices. The review retained the completion binding for WS-297, prior attempt history and compatibility checks. This approval covers source behavior.

## 2027-01-01 · Reviewed Windows inputs

Gameplay matched the independent integration approval to installed `delivery.lua` SHA-256 `335335333B0567C3EFDDFA6E53D0E5EB790E9F586C9A8B237F6B32F72A6A85F3`, `dispatch-bundle.lua` SHA-256 `1362861ACC4302EA056C07DE48E944F631CA2C177D13DCFBAD41A3F27A0A7AED`, and the adjacent `dispatch-thread.lua` SHA-256 `26005DB61FC84FC1EC2A202036A5915AF77AA6E36C201DA8E4246F015C1FEE2C`.

The resolver considers all recorded envelopes on the exact thread before selecting active slices. A sole first envelope can use a bare wake. A bare wake becomes ambiguous after another envelope is recorded, including when the first is released. A uniquely matched inactive envelope returns missing. Later prefixes account for wholly ended history. The fixture covers those transitions and preserves the claim conflict and per-slice write ownership checks. The adjacent thread case preserves the issue completion binding. Both focused run selections and the full suite matched the installed inputs described in [Verification](verification.md).
