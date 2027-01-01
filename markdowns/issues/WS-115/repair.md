# Repair

[Overview](README.md)

## Original finding

The presenter comparison requires independent same-boot timing provenance, but actual lifetime and common-scope evidence remains missing. PF77 also found duplicate terminal/drain callbacks could publish samples without a retained original edge.

## Correction

The first-edge correction preserves the original terminal and drain occurrence and prevents repeated callbacks from publishing a second sample. Rendering & UI accepted the source review. The 42 inert results apply to their original scope. The exact reviewed source digest is Unknown in the public evidence.

## Implementation references

The timing consumer is `tools/pipeline/domains/gameplay/contact/normalize.lua` with ordering in `tools/pipeline/domains/gameplay/contact/order.lua`. The reviewed producer change keeps the first retained terminal or drain observation once. The exact historical producer preimage, postimage and public applied revision are Unknown. No changes to ported consumer files are attributed to that producer repair here.
