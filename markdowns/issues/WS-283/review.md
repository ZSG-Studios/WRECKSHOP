# Review

[Overview](README.md)

## 2027-01-01 · Owner source readback

Rendering & UI traced the production and fixture imports to `record` and checked that neither importer calls `build` or `write`. Inverting only the two declaration edits in the installed source reproduced the exact before SHA-256. This check covers the source change and its two known callers.

## 2027-01-01 · J20 independent review

Approved the installed two-declaration change on main `eb71d739`. The current [producer](../../../tools/pipeline/domains/rendering/full_display_input.lua) matches the after SHA-256 in [Repair](repair.md), and its diff matches the earlier C27 review. The gameplay caller and closed-run fixture both use `record`. The receipt digest and origin checks still precede parsing of the same eight-field input, and the verifier source inventory still includes the producer.

After the matching MAIN release, run `gameplay-d29/full-display-input-from-closed-run` for the receipt, projected fields and refusal controls, and `layout/live-route-inputs` for verifier input retention. This was a static review.
