# WS-258 — Reject failed runs in live evidence readers

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Rendering

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Live evidence readers could accept artifacts from a launcher run whose terminal result was unsuccessful. Coverage was initially incomplete because fixture checks did not enter all affected readers.

## Repair and review

Rendering made the readers require a successful original launcher result. The changes covered steady, H11, viewer, frame and timing inputs, plus live comparison. Client reviewed the readers and Engine accepted the recorded sets, including the timing and comparison additions. Reviewed timing result reader `7923D549` and comparison origin reader `611779F2` identify two of the accepted files.

## Verification

The five `rendering-performance` failed-run cases passed 5/5 in result `89497AF3` with 136 matching pins. Testing & Validation independently confirmed the direct reader coverage and the live-comparison proof in `gameplay-compare` result `21BFA9DE`. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN opened the finding and later closed it after the direct reader checks satisfied the outstanding coverage requirement. Warden checked the closure.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. 89497AF3 finished at 03:14:12 UTC. The saved D0242CFC register already excluded this issue at the 04:01:31 UTC readback. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
