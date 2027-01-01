# Repair

[Overview](README.md)

2026-12-30 — Keep the worker used by the guest publication together with the corresponding exports and receipts. A later build changed the worker identity. Separately, recovery must read each record with its own key casing rather than rewriting the old plan.

## Original failure

P2 run 2CA7086B failed artifacts-current first, master 0C6909D2. The Rust movement helper rejected worker evidence. Guest records named E7C60FC9 while a subsequent combined build produced 5EFAF242. The exact failing field is Unknown. Six cases never started and P2 earned no credit.

## Applied changes

Applied in `tools/pipeline/domains/build/consumers_bridge.lua` (E2EB5BE8 → 45DC6A4D421356B76CA45F25694DDE7D52953CA7FFBEB7ED2D7B0FC57F84762C). The intermediate E36D11FE proposal was superseded. The full prebuild builds only the client. Checked startup compares the raw worker with retained and native-result bytes. Only the all-build-only path builds a standalone worker once and keeps both build streams. This avoids replacing the worker after guest checks. The original refusal came from `tools/pipeline/domains/build/consumers_native/src/receipts.rs` at line 452. The separate recovery reader corrected the current key to `Sha256` while retaining historical `sha256`. Public source revision for that reader is Unknown.
