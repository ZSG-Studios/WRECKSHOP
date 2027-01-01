# Repair

[Overview](README.md)

2026-12-29. Tooling Integration released exact entries D106–D143. The D29 plan, Full plan, Full display review and H11 native startup examples were assigned exact coverage rather than an unrelated path exemption. Portable coverage later reached D425, and D456 added the required contact Host revalidation row and its negative control.

## Applied change and source references

The final coverage entry `D456` in [the public consumer inventory](../../../tools/tests/suites/build-consumers/consumers.json) has `Disposition: keep` for `tools/tests/suites/launch-fixtures/cases/contact-host-revalidation.lua`. The paired [removal control](../../../tools/tests/suites/build-consumers/cases/consumer-row-removed.json) requires that row and exercises its deliberate omission. Readback SHA-256 values for these two current source locators are `0FAFA00EC6D0820624D724EC19163498736E9B387CF154A99ECACF87E9567D18` and `519CCDD9FC864114655C9C88521A0F245A5827539C85F12142EB402D324EDA31` respectively. The integration record identifies `tools/pipeline/domains/build/consumers_native/src/consumers.rs` at `14FCCAB7`.

The applied correction extends exact discovery coverage while keeping required entries enforceable. The exact commit and complete inventory preimage for the historical C82 closure are **Unknown** in the cited disposition. The current file hashes are source references, and the historical C82 observation remains the verification evidence.
