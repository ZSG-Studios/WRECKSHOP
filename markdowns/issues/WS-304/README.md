# WS-304 — Preserve provider release failure attribution

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** QA Infrastructure

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Windows EarlyMovement run 19EEE199 preserved the primary connect-ready-B failure but also reported a process or image finalization failure. The cancelled role terminals showed closed streams and empty owned jobs. The provider separately reported that release was unconfirmed because worker closure was outstanding.

## Repair and review

The launch status reader now reads the provider disposition even if the release callback throws. A known incomplete provider report or an explicit refusal keeps release unconfirmed and reports a provider-specific reason. An exception without an incomplete provider report still reaches the generic finalizer guard. Independent review confirmed that the first failure, native cleanup and genuine image-lease refusal remain separately represented.

## Verification

The ordinary offline Windows batch 3A20E4C4 passed all four launcher teardown selections on the reviewed sources. The controls covered provider report followed by a throw, explicit refusal, clean release, missing-report exceptions and genuine image disposal failure. They preserved the primary failure and cleanup evidence. [Verification](verification.md) records the original receipts. Live B admission and worker/provider completion remain separately tracked under [WS-170](../WS-170/README.md) and [WS-303](../WS-303/README.md).

## History

- 2027-01-01 · Separated provider failure attribution from the timing and worker completion requirements. Preserved the original failed run.
- 2027-01-01 · QA Release recorded the passing offline proof. QA Infrastructure returned the overview to Warden, who independently checked the original results before closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
