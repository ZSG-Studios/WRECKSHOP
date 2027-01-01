# Repair

[Overview](README.md)

Test Infrastructure updated the `stage.lua` mirror to include `selected-row-envelope`, `contact-host-revalidation` and `selected-original-acceptance` at their registered positions. The fixture comparison still checks exact order and membership.

### Applied source change

`tools/pipeline/domains/verification/discovery/stage.lua` changed from `7D84D0C1B0057127CE7F87DA616065DEDE28DE7B7937B803BE0A9942AF27D486` to `75B8FE99C77F96043B57126E43367DFB0C00E387E1FC7E72120BEDF98233CCF9`. Test Infrastructure installed the three missing entries after `contact-review`. They complete the independent mirror of `tools/tests/suites/launch-fixtures/suite.json` at `DEAC9030`, with the existing ordering comparison and negative control retained.
