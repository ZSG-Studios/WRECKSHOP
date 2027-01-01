# Repair

[Overview](README.md)

2027-01-01 · The workflow integration applies across four public Rust modules. The table gives read-back source identities, not Git commits.

| Module | SHA-256 | Applied scope |
| --- | --- | --- |
| [repair.rs](../../../tools/workflow/main/src/repair.rs) | 719C478E3D89BC0BEC28E52632BF64B05D7297BD43C41A02F315DFD30873396C | J07 binds ready and release to existing phase-specific pointers and receipt identities. Synthetic legacy behavior is limited to suitable fixture roots. |
| [desk.rs](../../../tools/workflow/main/src/desk.rs) | 344CE17423637C312774E196019640299137E66D30B5ABDAB697B1D015335A19 | J34 separates issue content from operational messages and preserves the ability to read historical messages. |
| [workspace.rs](../../../tools/workflow/main/src/workspace.rs) | 03EF591994D47666BE20498349EC40ACCE2E2634C05A40E42664B82010C3EF41 | Canonical workspace loading and detail revision handling. A successful detail refresh must recheck ownership and prevent an obsolete claim from authorizing work. |
| [rpc.rs](../../../tools/workflow/main/src/rpc.rs) | 03AD2F89FED820BF5599AA79E52BF828B9FDEF383FE7EEAA67542F56F3CBEFE2 | J17 routes issue context and message checks through CLI and MCP. Both a supplied ID and an inferred ID require a fresh canonical-context check. |

The pre-integration full-tree identity observed by J30 is unknown. Use the checked source identities and the specific reviewer inputs in [Review](review.md) rather than reconstructing an unobserved preimage. The fixture compatibility branch must remain usable in a fixture and must never substitute for missing or invalid canonical records in a real repository.

## R2 corrective source

2027-01-01 · The sole remaining R2 assertion read the open field after preserving the failed original. The installed [RPC source](../../../tools/workflow/main/src/rpc.rs) BDBE0554 adds an explicit true field to the open issue response and retains false for closed context. The [execution assertion](../../../tools/workflow/main/tests/issue_execution.rs#L159) retains its exact expectation. A passing aggregate on the adopted response remains due.

The [public Xmake route](../../../tools/workflow/main/xmake.lua) 642ED021 exposes generate-issue-index, check-issues, archive-issues and check-issue-archives on a separately approved native CLI SHA. It inherits both streams and keeps the guarded child wait. [CLI branching](../../../tools/workflow/main/src/main.rs) 892124B1 adds the separate Codex advisory watch-issues stdin operation. The [archive source](../../../tools/workflow/main/src/archive.rs) C4861952, [workspace read](../../../tools/workflow/main/src/workspace.rs) C7B93C88 and [canonical issue parser](../../../tools/workflow/main/src/issue_pages.rs) F5A9D2FA are the observed revisions. Exact independent adoption receipts for the full post-R2 combination remain due.
