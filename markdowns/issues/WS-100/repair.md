# Repair

[Overview](README.md)

## Original finding

The separate contact encounter has a presenter receipt producer and strict consumer but no ordinary normalization caller joining them.

## Correction

The ordinary live-normalize path calls the contact normalizer and joins each original presenter return to the corresponding client and retained physical observations. The reviewed contact-join fixture changed from BFE606F3 to FF70D9A6. Addons & Experiences integrated it and an independent source reviewer confirmed that the five added cases reach the intended branches. The original positive and four refusals remain.

## Implementation references

The installed caller is `tools/pipeline/domains/gameplay/live.lua`; the closed-input join is in `tools/pipeline/domains/gameplay/contact/normalize.lua` and `tools/pipeline/domains/gameplay/contact/live.lua`. The applied regression is `tools/tests/suites/launch-fixtures/cases/contact-join.lua`, `BFE606F38792032237DA55F1A25594BA28C87602481CA1EEFC5DD831F91057E9` → `FF70D9A6CF83E07D39014BF3BE95202B976B8051B27DCA4BB1743D67CEF8BEB0`. Each mutation writes a separate pinned fixture log, preserving the accepted original. The fixture keeps one positive and increases its refusal count from four to nine. The exact earlier caller-introduction commit is Unknown.
