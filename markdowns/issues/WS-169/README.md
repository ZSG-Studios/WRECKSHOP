# WS-169 — Prove same-name joins preserve distinct players

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server
**Next** After row 2 prerequisites and a separate MAIN release, verify both original same-name admissions and preserved A state in EarlyMovement row 2c.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Stage 1 `R4-IDENTITY-03` lacked coverage for two distinct player identities requesting the same display name, as required by [the runtime plan](../../plan/runtime.md#starting-and-joining). The original different-player authority case explicitly excluded display-name coverage.

## Repair and review

MAIN recorded integration of the Server roster, trusted profile path, admission seam, and DBEI3 case. The ordinary selected startup hands display names to the roster as profile metadata for independently admitted identities. Networking reviewed the case source at `34E17F0A`. The native case checks preservation of identity, roster, owner, revision, generation, counters and pending state.

## Verification

BATCH-R2 passed offline (`6CD13B83`). Windows First also passed `native-rust-server/different-player-admission-preserves-existing-owner` (`4C29F51D` on case `34E17F0A`, profile source `6831522F`). Launch-terminal proof `F5E44DA7` covered authored profile and launch inputs. After row 2 prerequisites and a separate release, use row 2c, the explicit same-name EarlyMovement opt-in. Bind the retained profile digest and two equal requested names to original roster and admissions with distinct player IDs, peers and epochs. Require B's baseline by anchor+784, preservation of A's identity, generation, owner, body, revision, position and contact state, and matching closed Host, worker, A and B results. Same-player replacement is separate. Matching live pair and independent closure: Unknown.

## History

On 2026-12-29 MAIN assigned the missing requested-name product boundary. On 2027-01-01 the Server readback confirmed Windows native and launcher controls with the live pair outstanding.
