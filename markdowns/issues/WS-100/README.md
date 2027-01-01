# WS-100 — Join original ContactDenial presenter receipts

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Addons & Experiences
**Next** After approved setup and the credited A-first ContactDenial run, independently compare both original closed client logs for the same run and session. Require live-normalize to report Result=pass and EvidenceLayer=independent-contact-comparison.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The separate contact encounter has a presenter receipt producer and strict consumer but no ordinary normalization caller joining them.

## Repair and review

The ordinary live-normalize path calls the contact normalizer and joins each original presenter return to the corresponding client and retained physical observations. The reviewed contact-join fixture changed from BFE606F3 to FF70D9A6. Addons & Experiences integrated it and an independent source reviewer confirmed that the five added cases reach the intended branches. The original positive and four refusals remain.

## Verification

2027-01-01. Original Windows offline launch-fixtures run 9374DC8A passed 16/16. Its single contact-join case executed one positive and nine refusals on fixture FF70D9A6. Master EA7D4582, selection 7561529E, case receipt 56DFA84F and detailed result D88AF44F match the original run. This is synthetic fixture evidence.

After approved setup and the credited A-first ContactDenial run, independently compare both original closed client logs for the same run and session. Require live-normalize to report Result=pass and EvidenceLayer=independent-contact-comparison. The credited live result is Unknown.

## History

- 2026-12-31 and earlier, retained register history. The original entry records the following evidence and earlier disposition.

> Testing 31 Dec, final offline review: `contact-join` passes (647307F7). Owed: real ContactDenial originals. Earlier: NEEDS LIVE RUN. The caller exists: `gameplay/live.lua`, `contact/normalize.lua`, `contact/live.lua`, `presenter.native`. Missing: closed A and B client logs from a real ContactDenial run accepted by `live-normalize`. That run needs WS-106 and the WS-121 slot repair. The production contact join also has no executing test; add one synthetic A/B closure case first. Wave 1 added join coverage: `launch-fixtures/contact-join` (not run). Handoff: `live-normalize` needs an independently pinned `--review-input` and must give `Result=pass`, `EvidenceLayer=independent-contact-comparison` for the same run and session, with the missing, duplicate and mismatched original refusals. `launch-fixtures/contact-join` ran and failed (E91E499C, "missing or duplicate commit"); Addons & Experiences is diagnosing.

- 2027-01-01. Reconciled the applicable original proof and current integrated source. The issue remains open at the state above.

- 2027-01-01. Independently matched the installed fixture to the completed case and its one-positive, nine-refusal result.
