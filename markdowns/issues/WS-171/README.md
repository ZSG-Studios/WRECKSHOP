# WS-171 — Bind consumed role and worker bytes to original EarlyMovement receipts

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client
**Next** After current ordinary role and stage binding and MAIN release of the announced EarlyMovement run, verify the original script/image custody, accepted worker load and sealed terminals.

## Finding

The Windows movement proof lacked a complete same-attempt join between the launcher image and script checks, the original client script read, and the sealed role terminal. It also lacked the join from worker `Loaded` to the Host's accepted load for the same worker incarnation and module. A staged digest establishes the staged bytes. Application requires its own observation.

## Repair and review

The integrated Client producer emits the successful supervised script-read digest from the bytes it actually parsed. The Evidence reader requires a unique matching original witness before original input, binds it to actual role/attempt/PID/capture plus image and terminal custody, and joins accepted worker load to the original worker and module. The ordinary Server registry includes its worker-ready ordering control. Installed source checked here is [input.rs](../../../game/client/play/input.rs) `61A277079EA770D583B9BE9CBCEE023EBEE150E5E97844FB50F7E320B5A61C51` and [early_bytes.lua](../../../tools/pipeline/domains/gameplay/session/early_bytes.lua) `99B31B614CC87C82F3A1A8C2D18D7AC790F0DE9844896F69C8D6574FAD31CBFD`. Client, Evidence, Server, and Networking retain their respective scope. Networking's compact EarlyMovement refusal remains a separate pre-start result. D39 and D41 stay with [WS-170](../WS-170/README.md).

## Verification

The current Windows native client-inline originals pass, with matching current test source hashes, in the 77/77 batch master `1C0E896DDD6969115C5B65645900BA50926795D00771F88C7C290026BAA7C7B2`.

- Selected success digest identifies consumed bytes. Leaf `AA5F93D0E8ACFF9FE64F179DD14C7EDAC3F02CCFF8916DE5409DAE65C18E2DBE`.
- Distinct consumed bytes with equal actions retain distinct digests. Leaf `2B8DE0D1D3CC29F319298E4242773264A76D8000BB1735E8F8DD94482DEE4274`.
- Failed or unobserved input supplies no load witness. Leaf `0C102C97DAFE7D8FCE52FA37840191606FC2AE7D1BBCCD4E44E7F6E2AA0D9CF7`.

The current Windows Server ordering leaf, registered movement executed-bytes leaf, and nested trace-reader leaf all passed on matching inputs. The three Client inline passes remain current. The older isolated reader proof retains its different scope and failed predecessor. Exact checks are in [Verification](verification.md). The remaining proof is a genuinely eligible credited EarlyMovement original after current ordinary role, worker, module and stage binding and MAIN's announced release. Bind A and B attempts, images, applicable script reads and sealed terminals. Match Loaded and Host acceptance to the same worker and module and independently observe application. Row 2 is diagnostic. Independent live closure remains Unknown.

## History

- 2027-01-01 UTC. Reconciled ordinary Windows and registered control originals against matching source. The named live original remains outstanding.

- 2027-01-01 UTC. Split the preserved issue into its own page and reconciled the current Windows evidence with the independent live-proof mapping. No closure or test release was recorded.

### Earlier offline disposition

Matching current Server ordering and the full wrong, missing, duplicate, and late evidence control set are Unknown in this readback. Reconcile the exact released Windows receipts with their source and staging inputs before repeating any check. After those prerequisites and the exact MAIN release, require a genuinely eligible credited EarlyMovement original. Bind A and B attempts, images and applicable script reads to their source streams and sealed terminals. Match `Loaded` and Host acceptance to the same original worker and module. Record application separately. The row 2 diagnostic supplies diagnosis only. Independent closure remains Unknown.

### Prior public intake

**Original finding**

The Windows movement proof lacks an end-to-end binding from actual image and script checks to the original client’s script read and sealed terminal, and from worker `Loaded` to Host acceptance. A staged digest alone does not establish actual use.

**Original progress and required proof**

Bind the launcher, client and terminal to the same original attempt, role, PID and capture. Match the worker completion to the Host’s accepted load on the same original worker instance and module. Verify application separately. Evidence's integrated source joins the client read, worker load and original terminal. The ordinary server registry includes the worker-ready ordering control. Verify wrong, missing, duplicate and late evidence controls and original receipt binding on matching Windows inputs. Rebuild affected roles and renew stage inputs before fresh original proof. Preserve D39/D41 under WS-170. MAIN: Client designs the binding first, then implements it. Networking: the compact-publication question is settled, a compact EarlyMovement run is refused before any role starts (`daybreak/launch.lua` FE817F4D); `worker-lifetime-role-hold-record` is not registered. Handoff: Proof also names `native-rust-server/worker-ready-precedes-reply-between-lifecycle-drains` and, in `native-rust-client-inline`, `selected-success-digest-is-consumed-source`, `equal-actions-do-not-alias-distinct-consumed-bytes` and `failed-or-unobserved-source-has-no-load-witness`.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
