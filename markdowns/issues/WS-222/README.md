# WS-222 — A wrong guest reply ended the worker

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons & Experiences

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A guest reply with a wrong owner, generation or sequence could terminate the worker with exit 1. The affected guest received no Fault even though the trace recorded a reply. The live worker loop lacked an in-process regression for this outcome.

## Repair and review

Addons & Experiences made the worker fault the affected guest and continue serving healthy guests. Server accepted the wave 1 source change. The regression puts all three mismatch variants alongside a healthy guest in one worker.

## Verification

`a-guest-with-a-wrong-reply-identity-faults-alone` passed in the recorded proof `280F253D`. The enclosing run identity and external live result are Unknown.

## History

- 2026-12-31 — The Warden recorded closure from accepted source and the passing isolated guest fault regression.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
