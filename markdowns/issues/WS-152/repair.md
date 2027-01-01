# Repair

[Overview](README.md)

2026-12-29 12:41:58 UTC. Workflow Tooling released a null comparison that requires present assignment keys on both sides. Identical invalid snapshots no longer trigger reconciliation or rebalance. Entry, removal and transitions into or out of readiness remain actionable, and ambiguous assignments still refuse.

## Applied change and source references

The historical helper `tools/workflow/queue-handoff.ps1` changed from `D5203277` to `4E2C8E1229A6603F42429DAE8CD36A315F60219F21B85F19F52710631850AE23`. Its regression `tools/tests/workflow/queue-handoff.ps1` changed from `376C0A70` to `71E1E86D0F55D70666AF2972994D7FFF8936F6A1B9E9F37EA9D3B20C39600E7C`. The preimage prefixes and full postimages come from the independent static review; the full preimage digests and exact commit are **Unknown** in that record.

The applied null guard checks the presence of both assignment keys before classifying two invalid values as unchanged. The added `unchanged-invalid` control checks a stable duplicate or unready view and four genuine transitions. Entry, removal, valid assignment changes and independent routing changes still request reconciliation. The resolver still rejects ambiguity.
