# Verification

[Overview](README.md)

## Original G2C fixture result

2027-01-01. Original Windows offline launch-fixtures run 9374DC8A passed 16/16. Its single contact-join case executed one positive and nine refusals on fixture FF70D9A6. Master EA7D4582, selection 7561529E, case receipt 56DFA84F and detailed result D88AF44F match the original run. This is synthetic fixture evidence.

Carrier terminal 0697AF34 closed with exit zero and drained streams. Independent aggregate readback 14A65F6E binds 13 nested producers and 414 supporting case results. Contact-join is an outer direct case. Its detailed result records the executed counts separately from the outer case receipt. Rehashed the originals and matched 18 affected contact source and descriptor pins to the current checkout, including presenter 9AC293DA, normalizer DBB04295, live join D8E724CB and order 44262CCD. The fixture compares synthetic records through the production reader. It supplies no live role image or original encounter credit.

## Remaining proof

After approved setup and the credited A-first ContactDenial run, independently compare both original closed client logs for the same run and session. Require live-normalize to report Result=pass and EvidenceLayer=independent-contact-comparison. The credited live result is Unknown.

## Dated evidence

- 2026-12-31 and earlier, retained register history. The original entry records the following evidence and earlier disposition.

> Testing 31 Dec, final offline review: `contact-join` passes (647307F7). Owed: real ContactDenial originals. Earlier: NEEDS LIVE RUN. The caller exists: `gameplay/live.lua`, `contact/normalize.lua`, `contact/live.lua`, `presenter.native`. Missing: closed A and B client logs from a real ContactDenial run accepted by `live-normalize`. That run needs WS-106 and the WS-121 slot repair. The production contact join also has no executing test; add one synthetic A/B closure case first. Wave 1 added join coverage: `launch-fixtures/contact-join` (not run). Handoff: `live-normalize` needs an independently pinned `--review-input` and must give `Result=pass`, `EvidenceLayer=independent-contact-comparison` for the same run and session, with the missing, duplicate and mismatched original refusals. `launch-fixtures/contact-join` ran and failed (E91E499C, "missing or duplicate commit"); Addons & Experiences is diagnosing.

- 2027-01-01. Reconciled the applicable original proof and current integrated source. The issue remains open at the state above.

## 2027-01-01 independent current public join readback

Evidence Integration rehashed contact/normalize.lua DBB04295D7F57DC987C90CBB14E42BC6BE2142BE52D35EE1D6554C32C3504DBD, contact/live.lua D8E724CB1E4532545A0C29CF6E31302CBFA802A6C64856432E9F91C45EEEBDCF, contact/order.lua 44262CCD96730D1A6D10A0B154962EEFABBB6AA983785A671F086611ECED8076 and contact/presenter.lua 9AC293DA12BDBCE78EAA638362C3838F7ACF6E9B413DF03860048C452E459247 under tools/pipeline/domains/gameplay. They match the affected public input identities in the existing G2C receipt reconciliation. No changed input in those four files requires a new fixture run from this readback.

The current public gameplay/live.lua (096509F54F7C28A256E7B7FB178C82422520176F9F053FF43C5ECCB0E69DF02F) routes live-normalize through contact.normalize, retains public observations even if independent review is missing and only proceeds through independently supplied closure and read review for the same run/session. Public collection alone remains GuestVerdict=Missing-Daybreak and cannot become comparison success. The code keeps the setup, original reads and cue digests distinct. No new fixture result or full transitive source equivalence is asserted by this targeted source check.

Pre-run dependencies remain the genuine frozen setup and StartupRef described in [WS-106 verification](../WS-106/verification.md), exact MAIN release and original closed A/B streams from that encounter. On those originals require the paired independent review and its digest, Result=pass and EvidenceLayer=independent-contact-comparison. No public-seam defect was established; independently reviewed live observations remain unavailable here.
