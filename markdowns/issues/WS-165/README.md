# WS-165 — Repair history controls that blocked Rust guest packaging

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds and MAIN, with Packaging and Voice review

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Rust movement packaging stopped when Cargo rejected two history assertions with E0277. Both calls used the error-propagation operator on an assertion macro that returned unit.

## Repair and review

Tooling & Builds removed the two invalid operators in the history cases. The assertions and the fallible history lookup were preserved. A diagnostic package then completed successfully.

## Verification

The ordinary offline Rust movement package completed 1/1 with exit 0. Parent `402043E1` and child `0FF01FF1` bound the published module `E021F151`. Packaging and Voice independently matched stamp input `054D060E`, 262 source paths and staged and published WebAssembly. The rebuilt history helper `B54C7014` passed subject eligibility and terminal receipt controls `0A3D7A61` and `C5B5E1D7`. Guest execution remained a separate check.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-29 — The original compile failure and subsequent diagnostic packaging success were preserved.
- 2026-12-30 — The ordinary package and history controls closed the issue at 16:55 UTC.
