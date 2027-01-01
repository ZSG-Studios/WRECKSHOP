# Repair

[Overview](README.md)

## Original finding

The combined reader pinned an older trace helper. The independently reviewed ordinary Full trace changes failed its strict hash check.

## Correction

The repaired trial reader E15BD06A hashes its helpers at startup and rechecks them. Reproducibility reproduced the stale refusal and reviewed both selected roles and the ordinary path. Client accepted the source.

## Implementation references

The portable reader is `tools/pipeline/domains/gameplay/trial/live.lua`, reviewed SHA-256 `E15BD06A048A9E3607CDB1E2FED327AAF80FED9F33A4F678D43919DDB6E5BBB6`. The registered check is `tools/tests/suites/launch-fixtures/cases/selected-row-source-change.lua`. The applied reader change replaced a stale fixed dependency pin with helper hashing at intake and a recheck before publication. The exact predecessor digest is Unknown.
