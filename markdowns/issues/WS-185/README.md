# WS-185 — Restored overlap must exit once and reach 100 mm

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Engine
**Next** After the credited EarlyMovement release, verify the original Host exit and the matched A checkpoint and B baseline.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The restored-overlap control did not identify the exit tick or assert 100 mm displacement. The paired consumer also failed to bind the displacement proof to the sensor exit edge.

## Repair and review

The [native control](../../../game/shared/physics/lane/cases/tests/restoring_an_overlap_suppresses_entry_but_preserves_exit.rs) checks all ten 10 mm movements, including both lane position and body transform, with no entry from the restored overlap. The sensor samples the start pose. It exits only on the 80→90 mm movement and has no repeated edge on the 90→100 mm movement or the following idle tick. The native body pin is `38E70F2EC9BE4D757E2A71D74BF24983A709DB1626870749F71E857B60D71FD1`.

The [paired reader](../../../tools/pipeline/domains/gameplay/session/early_paired.lua) binds A's original body and ownership to the consecutive Host commits and ordered publications at +166 through +168, then A's +184 checkpoint before B admission. Its pin is `B3D709C94EB284EE1BF6D4C5ABEEF11F1D215CDE8161DA6B75EC27E83934D09E`. Engine checked the integrated paths against the original issue. The executed-bytes case exercises the positive join and refuses missing, shifted or unordered exit evidence.

## Verification

The current ordinary native client recovery passed all 39 cases, including the restored-overlap control (leaf `70F107EEB28E1D7BA2B87DB74947A44EEA703C98B53DA151DF469241F67C35FC`). The standalone movement fixture passed with 61 controls (leaf `6642A45CDBD8252A5EFDA35A1C110EBDCBB9BAE9F007F1B22D8214FFAAA31A53`). The historical parent `9EDC5229` retains its earlier scope. The current passing B05 master `EA7D4582` binds the `trace-verdicts` parent `19F83EE0`, the 56 trace and 16 movement cases, and the 61-control child. Exact requested, observed and completed outer rows agree. All 799 outer, 229 trace and 190 movement source rows match the current inputs. The [detailed verification](verification.md) retains the joined receipts.

After the Stage 1 release, use an eligible credited ordinary EarlyMovement original. Match the original A body and ordered Host publication at +166 (70→80 overlap), +167 (80→90 unique exit) and +168 (90→100 without repetition), A's matching +184 receive, then original B admission and first baseline by +784 at 100 mm. Live result and closure reviewer are Unknown.

## History

- 2026-12-31 — Recorded passed movement and aggregate fixture evidence on their original inputs. Current native and live proof remained due.
- 2027-01-01 — Verified the current native leaf and retained standalone movement readback. Reconciled the new aggregate under its current source custody. Only the live join remains.

Original register intake (date of original finding Unknown).

> The restored-overlap control did not identify the exit tick or assert 100 mm displacement, and the early paired consumer does not bind its displacement proof to the sensor exit edge.

> Testing 31 Dec, final offline review: `early-movement-executed-bytes` and `trace-verdicts` current. Owed: `restoring-an-overlap-suppresses-entry-but-preserves-exit` (R3), live join. Earlier: Run the registered restoring-overlap control after review. Integrate or explicitly resolve the open consumer correction, then require the original same-body ordered Host edge and matched A/B movement receipts. A unit result alone leaves the live join open. MAIN: also needs `gameplay-movement/early-movement-executed-bytes`, `native-rust-client/restoring-an-overlap-suppresses-entry-but-preserves-exit` (unless a credited result on current inputs exists) and `launch-fixtures/trace-verdicts` (count now 61).
