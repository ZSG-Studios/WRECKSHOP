# Repair

[Overview](README.md)

## Original finding

The released native contact observations omit client occurrence fields required by the corrected reader.

## Correction

The native presenter return carries the original role, attempt, baseline and first-offer data into the typed join. The ordinary normalizer binds these to the original client stdout, capture and terminal, with the corresponding occurrence and baseline lines. The aligned registration and isolated end-to-end join had independent review. The current contact-join fixture FF70D9A6 adds native return refusal coverage.

## Implementation references

The public producer is `game/client/play/presenter_order.rs`. The consumer joins in `tools/pipeline/domains/gameplay/contact/live.lua` and `tools/pipeline/domains/gameplay/contact/presenter.lua`. The applied check at `tools/tests/suites/launch-fixtures/cases/contact-join.lua` changed from `BFE606F3` to `FF70D9A6`, covering missing and duplicated original returns and a late eligibility tick against the actual reader. The original producer commit and exact preimage are Unknown.
