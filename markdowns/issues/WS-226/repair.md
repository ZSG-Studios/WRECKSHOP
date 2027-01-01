# Repair

[Overview](README.md)

2026-12-31 — The repair ties launch preparation to the reviewed provider identity at the entry points. The regression covers valid preparation and inconsistent provider references.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `tools/pipeline/domains/daybreak/launch.lua` and `tools/pipeline/domains/daybreak/connection.lua` | Applied script changes require the reviewed provider identity throughout launch preparation. The provider change required replacement proof on the newer bytes. | The closure pins launcher `96F63310` and provider `829309B5`. Earlier reviewed launcher `83DC8610` and E provider `38E782F1` remain historical references. Exact pre-repair identities are Unknown. |
| `tools/tests/suites/launch-terminal/units/worker-lifetime-hook-binding.lua` and `tools/tests/suites/launch-terminal/cases/worker-lifetime-hook-binding.json` | Registered script regression covers accepted and refused provider bindings. | The F review binds unit `BC3B576E`, descriptor `9011BF17` and process wrapper `tools/pipeline/domains/launch/process.lua` `E5ED94C6`. |
