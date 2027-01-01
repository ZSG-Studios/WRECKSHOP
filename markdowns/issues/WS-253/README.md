# WS-253 — Expire pending connection handshakes

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Networking

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A pending handshake could stay active past the expiry of its connection token. The expiry check was limited to the opening request.

## Repair and review

Networking carried expiry through the handshake and removed expired pending entries. Daybreak reviewed the proposed server and token changes, `3DD08966` and `6E31D0BC`, and accepted the Host case. The upstream change is identified in the [upstream guide](../../upstreams.md).

## Verification

The snapshot D non-diagnostic Windows `native-rust-server` result `0A16D0F0` passed 194/194, including the Host case receipt `A773E263`. Source pins matched at closure. The result covers the pending-handshake time limit. Link ownership for copied answers is tracked in [WS-261](../WS-261/README.md). Upstream diagnostics have their own evidence requirements. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN opened the handshake finding and later accepted the snapshot D Host proof for the timing scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
