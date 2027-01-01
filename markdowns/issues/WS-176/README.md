# WS-176 — Preserve a nested batch failure when its receipt collides

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

A nested verification failure also hit a receipt publication collision. The outer result needed to keep the original marker and failure cause, report the publication error separately, and distinguish completed from unstarted selections.

## Repair and review

Test Infrastructure updated runner `29A4DF1F`. Workflow Validation independently reviewed dedicated collision control `C3A86857`. The control checks the original marker, primary refusal, secondary receipt error, prior passing selection, and later unstarted selection.

## Verification

Windows offline `verification-contract/batch-partial-verdict` passed in selection 6, receipt `29EAD2E7`. The nested failure retained its expected verdict and provided evidence for the passing outer control. Engine Suites independently corroborated the closure. Trigger for recheck: changes to nested verdict or receipt publication require the exact collision control and matching partial-result readback.

## History

- 2026-12-30 — The runner and dedicated control were reviewed, then Warden recorded closure from the ordinary selection. Later registered-source review retained that closure.
