# Repair

[Overview](README.md)

Startup & Selection shortened the root of the synthetic stage fixture. The shorter root preserves the internal staged layout, freshness checks and the binding between each case and its staged tree.

### Applied source changes

- `tools/pipeline/domains/launch/pins_cases.lua` — Startup & Selection replaced checked preimage `E446BF41` with `4EFA7FB8DF100E7275280534FB20C12E0D1673ADB9883181959AC3436415EA73`. The fixture allocates a shorter unique root for staged files while preserving the canonical tree, its case binding and final recheck. Full preimage SHA-256: Unknown in the reviewed records.
- `tools/tests/suites/launch-pins/suite.json` — Packaging matched unchanged inventory `2B167403C122B58E4E42EB10DF39999C1AF1CF35EA9BB7424D066C831504A6DD`. The repair changes fixture path construction and retains all twenty cases.
