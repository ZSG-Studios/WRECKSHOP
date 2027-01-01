# WS-145 — Separate A-only FullDisplay cues from addon contact denial

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Shared
**Next** On separate MAIN releases, verify the closed FullDisplay and AddonDenial originals, including the A-only third cue and the distinct no-cue/no-backfill result.

## Finding

NET90’s required A-only third cue conflicts with suppressing the same contact from the addon in the same scenario.

## Repair and review

D-29 assigns distinct requirements to two runs. FullDisplay masks B while preserving the third genuine A cue. AddonDenial denies the contact with no cue or backfill. Registered denial and viewer controls now exist. Shared reviewed the original third-edge owner, count and body checks. The installed viewer reader (39AE3F1A) and denial fixture (1A53751C) match the reviewed correction.

## Verification

G2C EARLY passed all 11 D29 cases (09248338), including viewer and denial refusals. B/22 selection 4 in `6CDDFE84` passed the adopted live-normalize option intake fixture `8837C1A1`, including the three accepted forms and five refusals. Separately require closed FullDisplay and AddonDenial originals under exact MAIN releases. FullDisplay must show the genuine third begin, right count/body/owner, worker/Host and A cue by +1376, and no B delivery or replay. AddonDenial must show its own third begin with no cue or backfill. Preserve restored role state at +1469 and original terminal evidence. The old NET54 original missed the third cue.

## History

- 2027-01-01 — Reconciled the original intake with closed G2C evidence. Independent final closure is Unknown.
- 2027-01-01 — Verified adopted option-intake coverage against the original selection and case receipts. Live proof remains open.

### Original register entry

NEEDS LIVE RUN. D-29 settles the contradiction: FullDisplay masks only B's view and AddonDenial keeps the control and requires no cue. Missing: two separate closed originals, FullDisplay and AddonDenial. No registered case runs `session/denial.lua`, `denial_workers.lua`, `denial_receipts.lua` or `viewer_contact.lua`. Wave 1 added reader coverage: `gameplay-d29/addon-denial-refuses-host-cue`, `-delivered-contact`, `-early-restoration`, `gameplay-d29/full-viewer-contact-refuses-leaked-cue`; routing in `gameplay/plan/checks.lua` is wave 2. Handoff: Also verify that `live-normalize` refuses both half-pair directions for each review input and the mixed pair, the third-contact count, body and owner refusals, and on the AddonDenial original no backfill with matching restored A/B state.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
