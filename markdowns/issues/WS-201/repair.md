# Repair

[Overview](README.md)

2026-12-30 — Compare the fixture assertion with both the registered files and their cases. Only the stale expectation changed from 61 to 62. The coverage check still requires equality.

## Original failure

P1W7-W (F8DDB510, master 6A54AC52) failed registration-coverage CA5F66EA. The assertion expected 61 files and cases while the registry contained 62. The suite committed none of the 35 earlier passes.

## Applied changes

Applied in `tools/tests/suites/verification-contract/cases/registration-coverage.json` (9B05CFD7). The historical fixture change was exactly `"count": 61` → `"count": 62`. The suite and coverage check remained the same. Preimage digest Unknown. The later fixture 19BE61DF expects 64. The 62-case result applies only to the earlier registration set.
