# WS-221 — Guest ABI header omitted worker field bounds

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons & Experiences

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

The guest ABI header omitted two ranges the worker already enforced. Values outside −1 to 1 for `dx` and −9000 to 9000 for `x_mm` were refused.

## Repair and review

Addons & Experiences documented both ranges in [the ABI header](../../../sdk/abi/abi.h). Server accepted the comment-only repair. Existing worker behavior supplied the implementation.

## Verification

Non-diagnostic worker-check `1C490625` and nine-guest check `C23D9B24` passed on matching inputs. Independent readback also tied fresh nine-guest results `143764D1` and worker-check `7092CAEC` to boundary case `F48C95B6`, `b1-values-just-outside-a-field-are-refused`.

## History

- 2026-12-31 — The earlier batch lacked fresh nine-guest coverage, so MAIN kept the issue open after source acceptance. MAIN approved closure after the worker and guest results passed.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
