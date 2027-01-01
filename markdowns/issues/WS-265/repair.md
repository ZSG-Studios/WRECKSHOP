# Repair

[Overview](README.md)

## 2026-12-31 · Implementation

The mutation leaves the frame number valid and removes only `h11Qpc`. The corrected case reaches the QPC guard after frame parsing. Removing the frame number would exercise a different guard.

## Applied changes

Applied `tools/tests/suites/rendering-physics/cases/hold-absent-frame-stamp.json`, `45643B75` → `AE5C1730`. The descriptor changes the expected diagnostic from the unsigned frame key to the positive `h11Qpc` stamp. The fixture still removes only the stamp in `tools/pipeline/domains/rendering/native/src/physics/fixtures/mutations.rs`. The separate proposal to remove the frame key was outside the adopted patch.
