# Repair

[Overview](README.md)

TB81 corrected the synthetic Host inventory at 780023EA. TI99 updated only the independent negative expectation to the current suite names at D04B51B9. Production registration and the ABI refusal predicate were preserved. QA74 independently compared both transitions, the current registry and the receipt.

## Dated record

2026-12-29. Retained TI97's first failure and TI98's separate 87/88 receipt 7695E174. TI99 completed at 10:29:17.164 UTC. Warden closed at 10:44:58 UTC.

## Source changes

Historical applied script: `tools/tests/discovery.ps1`, checked transition 780023EA to D04B51B9, single reviewed hunk 040AC44C. TB81 had first repaired the synthetic inventory. The final hunk adds the two shared and ten Windows-specific Host names to the deliberate ABI-package omission control. It preserves the refusal predicate and the production registry.
