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


## Public issue phase start and completion

2027-01-01 · I31 added `codex issue-start WS-### repair|review|verification` and `codex issue-finish WS-### PHASE BASELINE` to the native MAIN CLI. Both read the canonical folder directly, before paired desk setup. Start returns the assigned file path and a baseline bound to the issue, phase, original file length and four-file revision. Finish returns the resulting revision and path after verifying an appended substantive record. It refuses an unchanged phase file, an altered baseline prefix, changes to other issue files, malformed records and scope mismatches. The completion result carries no execution, closure or transfer authority.

The advisory archive matcher now receives the archive day already validated by the issue reader. It still checks the named ZIP and compares all four member bytes.

| Module | Installed SHA-256 |
| --- | --- |
| [main.rs](../../../tools/workflow/main/src/main.rs) | 11BFA1B2295E21EDDEA63512030FBC15A202860A4F2FD1C0754779CD5AC35A33 |
| [workspace.rs](../../../tools/workflow/main/src/workspace.rs) | C65306296F6204BBC11B3741542F050071A770D3E328EA6FC2B8AB978DA37086 |
| [issue_pages.rs](../../../tools/workflow/main/src/issue_pages.rs) | 5EF89F17BC0A4FCAB92666CE769037B82443599D128C528D17F8D1526E33FF36 |
| [archive.rs](../../../tools/workflow/main/src/archive.rs) | 92204CB6398E6AABE8B76F3B52DCA2172A042A918F19C3A90786D1942DD8430E |

Remaining proof requires a fresh MAIN release. Verify public phase start and finish on an isolated canonical folder without private desk files, refusals for unchanged, unrelated, malformed and differently bound records, and the existing archive and paired desk checks.

## Owner updates and recovery from published sources

2027-01-01 · Voice found that the cleanup queue could describe finished work
before the repairer had updated the issue. The former planning rule also
assigned confirmed edits to MAIN even when Voice had the decision in context.
Voice changed the [team procedure](../../team.md#same-turn-issue-updates),
[recovery plan](../../plan/delivery.md#recover-on-another-pc) and
[decision D-32](../../plan/decisions.md#answered). The owner now records
the work before returning. Writers on one issue take turns only during
the short update to its four-file revision. Source work stays parallel.
Recovery uses versioned project inputs and role duties without old chat IDs.

| File | Before SHA-256 | After SHA-256 |
| --- | --- | --- |
| `markdowns/team.md` | `328AE653CCC2A1D159B3811D80EFE4FCD402D3B361FC9FA18A8A09CA2176CB4A` | `6A3FBB959B27D90B98953544C917379CAF031F2B249748EAD1F90F06AC034F09` |
| `markdowns/plan/delivery.md` | `08F7374DAA437F2AA77F22B36BB7DB26032781DE94144C34844EC91EFCD5B013` | `86DD18F4A606F82677BA0CB2FE459A0F74855DB3940A81193725AF50F14FE68C` |
| `markdowns/plan/decisions.md` | `C3DBF2F1213BF873597D37CA6C0825BA9C086A6C9D3ED46CA3C135AA9BFE0DA5` | `19EF40C3ED04F7C7CB06DB64C30BD0D568F22B9D210D5B22B84A4D38C36FA551` |

The planning diff passed the whitespace check. This entry predates a
verified phase command for the new tool. It has no command receipt.
Keep the issue open for the focused update checks and independent review.
