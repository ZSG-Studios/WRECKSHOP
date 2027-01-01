# Repair

[Overview](README.md)

Testing & Validation changed the required-suite listing behavior so loss of `suite.json` is reported as a missing suite and the invalid-suite reason and detail survive.

## Applied repair — 2026-12-31

Testing & Validation applied the required-suite classification and diagnostic retention in `tools/pipeline/core/registry.lua`. The corresponding controls are `tools/pipeline/domains/verification/contract_registry.lua` and `tools/pipeline/domains/verification/contract_fixtures.lua`. Engine reviewed `contract_registry.lua` at `60D3D3CB` and the follow-up `unknown-suite` case at `506DB0C4`. The original registry preimage and separate closure hash for `contract_fixtures.lua` are Unknown.
