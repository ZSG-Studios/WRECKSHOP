# WS-212 — End a trial Host on selection refusal

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Server

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The trial Host update could discard a selection error without logging or exiting, leaving a running Host without its selected trial. The companion proof also needed to show which installed protocol schema an affected Host used.

## Repair and review

The [trial update](../../../game/runtime/launch/gameplay.rs) keeps the Host alive while selection is pending. A supplier or binding refusal is logged, published once and queues one error exit. Networking accepted the source repair.

## Verification

The original ordinary trial suite passed 98/98, including `server-refused-selection-ends-the-host` (master `46DE860BA3CBBFD05D71FBCC60F57D962A6E6064597B013B3A324E2CB4041ACD`). The ordinary 194/194 server suite also passed `protocol-diagnostic-covers-each-hosts-installed-schema` (leaf digest prefix `082F07D0`). Independent readback joined the exact case and original result for each. The log statement was inspected in source. An independent captured Host refusal line and paired live trial behavior are outside the accepted proof.

## History

2026-12-31 — The focused diagnostic passed first. The later ordinary trial and server originals supplied both required cases and MAIN accepted closure on those inputs. Later runner bytes require applicable requalification before carrying the trial result forward.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
