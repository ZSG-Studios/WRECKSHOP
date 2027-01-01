# WS-237 — Harness prebuild drops failure evidence

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The Windows game-harness prebuild could lose the caller's streams and start or timeout callbacks. A compile error could therefore leave no caller exit code or logs. The earlier fix also skipped the stop callback if harness setup failed before the final command.

## Repair and review

Tooling & Builds corrected the caller stream and callback handoff in `cargo.lua` (`E5B141B9`), including the early harness setup failure. Engine accepted the source and later approved the corrected case (`D87DF0BB`).

## Verification

`launch-entry/cargo-prebuild-evidence` passed in retained run `85AB4CB1`. That focused result covers the reviewed prebuild return path. If stream, callback or setup ordering changes, rerun the focused evidence case on those bytes.

## History

2026-12-31 — Original run `A75B88A8` failed in the case fixture. Engine withdrew its earlier fixture approval, retained its source approval, and approved the corrected case before the passing closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
