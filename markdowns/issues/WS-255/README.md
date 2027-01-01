# WS-255 — Record genuine clean peer leave on the Host

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server and Networking
**Next** At MAIN release of credited FullDisplay, verify the original B:1 leave and same-peer Host Clean retirement by the away checkpoint.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The Host recorded only timeout or unknown retirement. A normal disconnect was journaled as unknown, which would stop credited Full run 5 at its required `b-clean-away` checkpoint.

## Repair and review

MAIN confirmed the source defect and retained the clean gate. Networking owns the positive receipt signal for the original peer's disconnect, and Server owns the retirement classification in `game/server/authority/edges.rs`. Both review the other's boundary. Timeout retains its classification and a matching positive native expiry takes precedence over a stale leave. Expel, replacement, and Host stop cannot earn a clean result.

## Verification

First196 passed 196/196 with the updated `native-rust-server/only-a-received-disconnect-retires-clean` leaf `BD1508F1` (fixture `40C99B28`, peer timing `742E7A90`). The prior ordinary run also passed the exact client-origin leave and timeout controls. The old compile-failure original is retained separately. On the next eligible, released credited FullDisplay row 5, match B:1's own clean leave to the same peer/player/epoch Host Clean retirement by `b-clean-away`, and retain the original receipts through B:2 succession and complete terminal. B:2 crash-away requires its separate Timeout witness within its unchanged cutoff. Qualifying live result and independent closure: Unknown.

## History

MAIN confirmed the original unknown classification. On 2027-01-01 independent Server readback matched the changed clean-leave fixture, native image and original passing leaf. The credited Full clean-leave proof remains open.
