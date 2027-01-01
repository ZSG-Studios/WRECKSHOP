# WS-181 — Join guest-check receipts after native success

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Native Guests; Reproducibility

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The original guest check completed natively, but its outer wrapper refused during receipt readback. The two results needed to remain distinct because native success alone did not establish the worker and Rust evidence join.

## Repair and review

Native Guests corrected the keyed receipt reader and preserved separate native and wrapper outcomes. The corrected readback binds the original worker, guest payloads, ordered ABI cases and child terminal and stream evidence. Test Infrastructure independently checked the completed originals.

## Verification

The Windows nine-guest result `766ED7D4` and matrix `A2233A35` passed 9/9 with native and wrapper exit zero. Same-run Rust `85C6AAEC` and worker `E97074A7` matched worker image `E7C60FC9`. The join covered 11 original receipts, 459 worker cases and 11 payloads with no postflight errors. MAIN accepted the scoped closure. Trigger for recheck: changed receipt shape or producer identity requires the same original-backed joins and independent terminal readback.

## History

- 2026-12-30 — Original wrapper refusal `81856528` remained historical. A separate zero-start refusal `EC641532` belongs to WS-195. Warden closed WS-181 only after the distinct ordinary run and keyed readback passed.
