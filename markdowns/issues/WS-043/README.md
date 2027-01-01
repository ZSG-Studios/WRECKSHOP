# WS-043 — Keep the paired gameplay reader on the reviewed trace

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Gameplay and Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The supplemental GameplayZero and GameplayImpaired reader pinned a stale trace. The first composed run also refused a peer dictionary shape. The next reviewed normalizer superseded its trace pin again and reopened the issue.

## Repair and review

Gameplay and Evidence compared dependency semantics, updated the trace binding, and normalized dictionaries after source verification while rejecting JSON case aliases. The first integrated pins were `666F8AA4` for the trace and `B2B7BB4C` for the bridge. RP38 and EV50 handled the reopened dependency and caller routing.

## Verification

Warden verified the first exact composed synthetic result `2DAFAA39`: both legs passed and three negative controls refused. The reopened original paired caller independently matched both 58-tick roles per leg and the original 4/5 effect outcomes. Wrong ordinal, missing B, and JSON case-alias inputs refused. This was supplemental offline reader proof. Genuine schema-3 producer, input, and capture evidence remains a separate Stage 1 obligation.

## History

2026-12-29 00:44:15 UTC: First scoped closure, 522.10 seconds from the earliest retained refusal. 01:04:24 UTC: Reopened after the normalizer superseded the trace pin. 02:12 UTC: Warden recorded the later exact paired closure, 328.400 seconds from the installed change to the integrated verdict. The stale-trace and first composed refusal remain historical.
