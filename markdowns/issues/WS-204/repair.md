# Repair

[Overview](README.md)

2026-12-30 — Refresh the adapter expectation only against published bytes. Keep the matching payload unchanged. Add both directly read inventories to built-consumer selection and only inventory.json to history selection.

## Original failure

P2G6R2-W B211B4AB failed adapter-bytes 6C29938E, master AA9F8A8E. Reference 5AF0B7BA expected D929946D for dotnet.wasm. The published adapter was 5F4BB426 while payload E1C52BDA still matched. Five prior observations were uncommitted and validator-refuses never started.

## Applied changes

Applied in `tools/pipeline/core/verification_sources.lua` (956B5E14). Both built and history plans bind `tools/tests/suites/build-consumers/inventory.json` (09BCAC51). Only the built plan of those two also binds `tools/tests/suites/build-consumers/consumers.json` (5AF0B7BA → 7CA02E7D), with adapter digest D929946D → 5F4BB426. The history path avoids an unrelated reference dependency. The applied regression in `tools/tests/suites/layout/cases/registered-sources.lua` changed from interim 8165AF20 to B5C4D3CC31D7E849CB8E418441035D6DC5D7F34EC7B89215FAC4858448D64A21. Collector preimage digest Unknown.
