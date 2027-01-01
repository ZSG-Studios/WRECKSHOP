# Verification

[Overview](README.md)

2027-01-01 · Author static readback matched 14 of 14 registered physical selectors. No ordinary or diagnostic run started for the consolidation.

After J19's independent review and an exact MAIN release, verify each of these seven selectors in both [native-rust-client-inline](../../../tools/tests/suites/native-rust-client-inline/suite.json) and [native-rust-worker-check](../../../tools/tests/suites/native-rust-worker-check/suite.json):

- `wire-vectors`
- `split-and-join`
- `invalid-frames`
- `session-order`
- `correlation-and-expiry`
- `movement-session-stream-boundaries`
- `movement-session-vectors`

Require matching native binaries, exact filters, repaired coordinator and registered leaf digests, expected completed cases and successful signed exits. Include the untouched movement-session-vectors cases because both harnesses compile the changed coordinator. Reconcile any earlier guest receipts whose input manifests include the edited files through [guest freshness](../../../tools/pipeline/domains/build/freshness.lua). Carry forward earlier evidence only where its relevant inputs still match. New result identity is Unknown.
