# Repair

[Overview](README.md)

2026-12-31 — Engine changed the suite runner from `70BD6CB8` to `2326F00C`. A case must return exactly one value. The runner identifies the case source when no value or multiple values are returned.

## Applied source

The applied variant includes these reviewed SHA-256 prefixes.

| Repo-relative path | Before | After |
| --- | --- | --- |
| `tools/pipeline/domains/launch/suite.lua` | `70BD6CB8` | `2326F00C` |
| `tools/tests/suites/launch-terminal/units/case-without-result.lua` | New | `D072A8C2` |
| `tools/tests/suites/launch-terminal/cases/case-without-result.json` | New | `6C866F9D` |
| `tools/tests/suites/launch-terminal/run.lua` | `05D3A516` | `C09266C3` |
| `tools/tests/suites/launch-terminal/suite.json` | `74BB0FBF` | `71CDCC2E` |
| `tools/tests/expected.json` | `FBA9A29D` | `E4DC8A09` |

The runner checks the number of callback return values and includes the registered source in arity failures. This makes a missing result diagnosable and prevents a malformed callback return from being credited. The registration identities describe the applied variant without the unrelated WS-002 change.
