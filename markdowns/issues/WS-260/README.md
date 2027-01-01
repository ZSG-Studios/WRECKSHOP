# WS-260 — Keep Windows build waits from stopping the poller

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Rendering

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Repeated timed waits on a child could leave duplicate scheduler registrations. The stale registrations could stop the poller after the child exited and break later waits in the process.

## Repair and review

Rendering integrated the Windows wait correction alongside WS-167. The guarded wait uses the native process handle outside scheduler registration. Engine accepted the two reviewed patches `2302CBC0` and `ED6FBBA7`.

## Verification

`launch-fixtures` passed 16/16 (`C27B4BE5`), `native-world` passed 35/35 (`843F85EF`), and `layout` passed 24/24 (`A50D8528`) including `build-wait-slices`, with no reported poller error. Warden checked cases and pins. The explanation of the scheduler internals came from source review. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — MAIN approved closure after the Windows regression and adjacent suites passed.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. A50D8528 finished at 01:07:41 UTC. The saved 3D8FDC9F register recorded this closure at 01:08:22 UTC. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
