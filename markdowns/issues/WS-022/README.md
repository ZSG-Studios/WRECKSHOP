# WS-022 — Rejoin lacks authoritative retirement timing

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Networking
**Next** After the Windows release, independently review the inside-timeout and moving-owner originals with exact last-receive, expiry, and original A continuity.

## Finding

Rejoin evidence lacks authoritative last activity and timeout timing for the retiring peer. The original stock `crash-rejoin-inside-timeout` omitted observer A required by `R4-REJOIN-01`. In the distinct moving-owner case, source review found the witness compared a same-tick publication to a commit journal row captured in a later schedule.

## Repair and review

Server accepted the first repair by source review. Networking's original A observer is installed. Current registry `A64A2702`, collector `9FFDCAC2` and independent reviewer `E84F646D` bind distinct original and replacement peers, their ordered events and native last-receive/expiry observations. Moving-owner joins the real A effect and publication before replacement activation, using independent observations of original B exit and Host timing. Observer, numeric and clock checks remain variant-specific.

## Verification

BATCH-H1b passed `launch-terminal/rejoin-owner-sequence` and `launch-terminal/moving-owner-send-window`. F B05 refreshed the older stale `gameplay-rejoin/receipt-complete-crash` proof on its own inputs and passed `launch-fixtures/rejoin-plans-and-receipts`. B19 on G2C passed 28 native replay cases; its synthetic example does not supply an actual retiring peer's last receive.

On a fresh approved Windows release, obtain separate inside-timeout and moving-owner originals with A connected throughout the crash. Run independently pinned `live-rejoin-review` for each. Bind the original exit before the exclusive cutoff, native clock and last activity, retirement, fresh admission, original +210 baseline and +254 checkpoints. For moving-owner additionally require real A movement and same-tick publication before B activation, with the correct first baseline and no replay. Preserve the linked negative control, current applicable `launch-fixtures/rejoin-plans-and-receipts` and `gameplay-variants/immediate-after-crash` results, and WS-002's actual measured deadline failures. Keep concurrent proof separate.

## History

- Initial audit identified that the rejoin effect expected an owner the server had correctly cleared, causing correct stock and concurrent runs to be refused. The audit also found no offline live-verifier callers, a strict six-tick send lead that refused a legitimate late frame, and no Rust case pinning publication and commit write order.
- Networking's released controls added three rejoin cases and five variant cases. The Launch mirror and shared inventory were identified as prerequisites before Windows proof. Preserve DB66, the numeric reader checks, and the genuine post-exit observation under [WS-002](../WS-002/README.md).
- 2027-01-01. Closed F and G2C fixtures retain their applicable scope. Full current originals and independent Windows comparisons remain due.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
