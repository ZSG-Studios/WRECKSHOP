# WS-076 — FullDisplay trigger missed when fixed ticks batch

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Engine
**Next** After the FullDisplay release, compare each original committed trigger with its application and the previous application.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The ordinary display scheduler candidate missed its authored trigger when one app update committed multiple fixed ticks. The trigger belongs to the exact committed fixed tick. An update-level observation can skip that tick or see it after the application window.

## Repair and review

The ordinary FullDisplay scheduler checks the exact committed tick, preserves the authored deadlines, and requires the previous application before the next trigger. The current implementation is in [the display scheduler](../../../game/server/sessions/presentation.rs) (SHA-256 `F2819D0534795808BCF9E0D991124426EA6F185038692D6182180E4DA2AC8EBE`). Server supplied the trigger fix, Physics reviewed batched, single and zero-visit behavior, and Networking independently reviewed the earlier source. That review's original implementation and case pins differ from the current pins. Retain it for the earlier inputs.

## Verification

BATCH-R2 passed offline (receipt `B06497D2`). On 2027-01-01 the exact current native case `full-display-schedules-only-at-the-authored-trigger-with-actual-prior-application` passed in the 196-case ordinary server run. The case source is `1B94C18250789B891DD4D0240F355D47B2EF1000BB9BFD8171AC6D371C4FAF61` and its receipt is `3E80D600F76AB4728677685DCD6EF928BA02AC664D72FA0B838682D75C482DFD`.

The remaining check is the existing credited ordinary FullDisplay run. After review of the current pins, applicable control and publication evidence, and the Stage 1 launch release, join each actual committed trigger to its application and the preceding application at the next trigger. The FullDisplay diagnostic can help diagnose a miss. Closing requires the credited original. Live result and closure reviewer are Unknown.

## History

- 2026-12-31 — Offline trigger and prior-application coverage recorded. Genuine FullDisplay timing remained due.
- 2027-01-01 — Current native case passed. Kept the existing FullDisplay proof requirement.

Original register intake (date of original finding Unknown).

> The ordinary display scheduler candidate missed its authored trigger when one app update committed multiple fixed ticks.

> SV58 checks the exact committed trigger and preserves prior application and deadline conditions. PH37 verifies real batched, single and zero-visit controls before adoption. Networking accepted the current display source by reading (`presentation.rs` 543710E4, `live/mod.rs` 48385762, case 338F330F); genuine FullDisplay timing is still required. BATCH-R2 offline case passed (B06497D2); live timing remains.
