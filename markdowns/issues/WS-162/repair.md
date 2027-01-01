# Repair

[Overview](README.md)

The repair moved the worker and world paths from one outcome per command to case-level reporting. The reader takes the original native test log as input, joins the result to the selected case inventory and keeps the original command outcome. Correcting the world receipt root ensures the reader joins the intended world's execution. The ungrouped Linux and macOS server route remains a separate qualification task.

## Applied sources

MAIN recorded the original-log reader, inventory and the corrected world receipt root as integrated on 2026-12-29. The workspace and package producers are in [workspace.lua](../../../tools/pipeline/domains/build/workspace.lua). The exact standalone before/after identities for the reader and the world-root hunk are Unknown in the retained integration note.

Tooling & Builds also applied a receipt-side correction in [receipts.rs](../../../tools/pipeline/domains/build/consumers_native/src/receipts.rs). The reviewed file moved from SHA-256 `C4386E300E7C4AE5BB8E46843AAFF6A77E9B70A1148AFD742E20291225021C6B` to `2416035FD593BCEDCE721BDA0602B95FCA044628DFF84929E306E2CEEC65D1CC`. It refuses extra launcher arguments for the Windows package route and checks the exact offline Cargo operation, feature selection, target, role and terminal stage for workspace results. No Unix route or package-lock change was part of that correction.
