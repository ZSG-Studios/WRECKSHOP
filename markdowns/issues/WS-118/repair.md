# Repair

[Overview](README.md)

## Original finding

The presenter normalizer compares the native Windows process ID and the separately assigned capture ID as if they were the same value.

## Correction

The integrated presenter reader binds the native Windows PID to the original child and retains the separate full-width capture identity for downstream comparisons. The current presenter source is 9AC293DA. The reviewed fixture FF70D9A6 preserves native PID mismatch cases and adds missing, duplicate and late original presenter cases.

## Implementation references

In `tools/pipeline/domains/gameplay/contact/presenter.lua` (`9AC293DA12BDBCE78EAA638362C3838F7ACF6E9B413DF03860048C452E459247`), the native payload PID is checked against `NativePid`, and the downstream observation keeps the corresponding capture `Process`. The applied regression in `tools/tests/suites/launch-fixtures/cases/contact-join.lua` moved from `BFE606F3` to `FF70D9A6` and retains the wrong-ID refusals. The exact historic presenter correction preimage is Unknown.
