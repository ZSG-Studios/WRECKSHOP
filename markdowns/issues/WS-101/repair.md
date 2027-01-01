# Repair

[Overview](README.md)

## Original finding

The proposed receipt adapter and native presenter added three required source files that the layout inventory did not assert.

## Correction

Test Infrastructure added the paths and Engine Suites independently verified all three additions and separate missing-file refusals. The portable layout has equivalent required-file checks for presenter, adapter and suite runner.

## Implementation references

The portable refusal case is `tools/tests/suites/layout/cases/presenter-source-refusals.lua` (`D3D64B27`). It binds `game/client/play/presenter_order.rs`, `tools/pipeline/domains/gameplay/contact/presenter.lua`, and the `tools/tests/suites/gameplay-contact-presenter/` manifest and runner, and exercises the missing-source refusals. The historical required-file inventory moved from `41462481` to `B12B7CD6` with three additions. The historical and portable checks remain separate applied scopes.
