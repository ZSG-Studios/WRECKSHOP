# Repair

[Overview](README.md)

2026-12-31 — This was a documentation correction. The worker's existing field validation remained authoritative and the header now describes the two inclusive ranges.


## Applied change references

The closure records establish application of the changes below. The historical landing commit and exact original diff are Unknown. Recorded source hashes identify the reviewed bytes and do not identify a new verification run.

| Repository path | Applied change or coverage | Recorded identity |
| --- | --- | --- |
| `sdk/abi/abi.h` | Applied comment-only documentation change for both movement field bounds. It aligns the public ABI description with existing worker validation. | Author's saved SHA-256 `BBDC0C130D567B6C080BD63F3F4B38DF6B09B99BD169CA38A4817EE8E949D1D5`. Exact prior header identity is Unknown. |
| `tools/tests/suites/native-rust-worker-check/cases/b1-values-just-outside-a-field-are-refused.json` | Existing worker boundary selector and fresh guest checks provide coverage. | No test script change is recorded for this documentation repair. |
