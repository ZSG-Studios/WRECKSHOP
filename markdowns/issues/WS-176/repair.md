# Repair

[Overview](README.md)

On 2026-12-30, Test Infrastructure updated the runner to preserve the nested primary failure and separately attach a receipt publication error. The dedicated collision control exercises a write refusal after a prior selection succeeded. Later selections must remain unstarted and the original failure marker must be retained.

## Applied source

Applied source identifiers: [`tools/pipeline/core/runner.lua`](../../../tools/pipeline/core/runner.lua) `29A4DF1F`, and [`batch-partial-verdict.json`](../../../tools/tests/suites/verification-contract/cases/batch-partial-verdict.json) for the registered regression (reviewed control `C3A86857`). The runner appends receipt publication failure to its primary result and stores `receiptError` on the selection. The exact prior runner digest is Unknown.
