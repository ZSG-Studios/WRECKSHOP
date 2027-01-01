# WS-003 — EarlyMovement held frames fail strict pairing

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client
**Next** After MAIN releases eligible Windows EarlyMovement row 4, verify the original A first-four held pair with adjacent PNG/PF1 evidence and the unchanged 120/360 readbacks.

## Finding

QA72 and QA83 P46 failed the first-four EarlyMovement held-frame criteria. QA83's 100.4471 ms hold occurred at frame 127. Each of the four immediate successors at frames 145, 157, 192, and 199 advanced fixed work and confirmation before the separate input miss tracked in [WS-157](../WS-157/README.md). Ordinary O1-E passed live movement and shutdown. Its independent A readback measured a 100.5372 ms hold at frame 1272. Candidate frames 1299, 1324, 1337, and 1354 retained zero fixed work with the prior tick unchanged. Every immediate successor advanced one fixed visit and one confirmation, so the reader selected no second image. The cause of the observed frame cost remains Unknown.

## Repair and review

The portable path now carries the original attempt's `frameControlRequested` through launch, process observation, and collection. The collection verifies the attempt and capture identities and the requested control. Reviewed Client-side change and readback preserve the original first-four criteria, actual adjacent native frames, and the 120/360 readbacks. The dev dependency optimization was accepted on source review. Artifacts or receipts tied to the earlier manifest remain scoped to those bytes. The historical 8.33 ms frame-cost estimate is unmeasured and supplies no verdict on whether either frame qualifies.

## Verification

The O1-E movement/shutdown pass stands in its original scope. D100-E retains seven A timing TSVs and three PNGs for diagnosis. Its collector did not run. D101-E failed at paired readiness before either release. D102-E failed at B connect-readiness and produced no paired collection. Its independent readback `74DF614C` measured 100.1183 ms but found zero qualifying starts. Each of 46 zero-fixed samples still applied one confirmation. D10's cancellation remains historical. None of these originals establishes strict pairing.

After matching Windows prerequisites and MAIN's exact announced live release, use the eligible existing row 4 EarlyMovement frame-control run. Require original A, the requested and actual hold, a qualifying first-four adjacent pair with the unchanged zero-work and confirmation criteria, matching PNG and PF1 evidence, and both 120/360 readbacks. Row 2 is diagnostic. Supporting offline case names are retained below. The complete matching supporting receipt set is Unknown in this review. Independent timing and presentation review is required before closure.

## History

- 2027-01-01 UTC. Split the preserved issue into its own page and reconciled the current Windows evidence with the independent live-proof mapping. No closure or test release was recorded.

### Prior public intake

**Original finding**

QA72 and QA83 P46 both failed the original first-four EarlyMovement criteria. QA83 measured a 100.4471 ms hold at frame 127. All four successors, frames 145/157/192/199, each advanced fixed work and confirmation before the separate later input miss. Ordinary O1-E `7F746AFF-2BCF-4951-8814-7AFF3DB50D2C` passed live movement and shutdown. The independent A held-frame readback is negative for strict pairing. At frame 1272 the observed hold was 100.5372 ms. Each first frame 1299, 1324, 1337 and 1354 retained zero work and an unchanged prior tick, but each immediate successor advanced one fixed visit and one confirmation and was ineligible. No second image was selected.

**Original progress and required proof**

Portable source now binds `frameControlRequested` across the original attempt, process observation and collection. Require independently reviewed original A evidence and the unchanged 120/360 readbacks and first-four criteria. Preserve both failures, D10 cancellation and separate WS-157/158/159. Preserve the ordinary movement pass and the independent negative held-pair evidence. Obtain an eligible A held pair under the same original criteria. D100-E `0ECCD53F-FB88-46A1-8A02-75DB4444A353` ended at 13:58:40.6418954 UTC. Seven original A timestamp TSVs, including `frame-render-spans.tsv` and `frame-runner.tsv`, and three PNGs are retained for static diagnosis. The collector did not run and no sealed paired collection or first-four verdict exists. Preserve O1-E's historical movement pass and separate negative held pair. D101-E `351CEE6F-5907-45C1-8047-CCA5D221449E` failed at paired readiness before either release. No paired collection or frame-timing verdict. Keep D100-E's retained A timestamps and O1-E's separate movement and held-pair results. D102-E `083902FB-099B-4DF1-848C-3741F9AE405C` ended at `connect-ready-B` with no paired collection. The original held-frame criterion remains open. Independent D102-E readback `74DF614C` retained a 100.1183 ms hold but zero qualifying starts. The 46 zero-fixed samples each applied one confirmation. Require the unchanged original first-four proof on an eligible live run, with independent timing and presentation review. MAIN keeps the criterion. A pair needs two consecutive zero-visit frames, so frames under about 8.33 ms; retained runs averaged 12 to 14 ms. Client finds the frame cost. Wave 2: dependencies now build optimized in the dev profile (root `Cargo.toml`, MAIN decision; accepted on source review). Images and receipts bound to the old manifest are stale. The 8.33 ms result is unmeasured; check COMPILE-1 artifacts, then run the frame measurement. MAIN: supporting checks that must pass, with no closing credit: `rendering-frame-native/closed-manifests-require-agreed-format-before-reading-capture`, `rendering-frame-evidence/request-before-release`, `rendering-frame-evidence/first-successor-ineligible`, `rendering-frame-evidence/wrong-request-kind`, `native-rust-client/hud-rejects-stale-confirmation-without-dirtying-unchanged-labels`. Closes only on the live frame pair.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
