# WS-272 — Dispatch overlapped two shared build-helper claims

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Workflow Coordination

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Two ordinary originals reached different shared-helper locks and completed zero cases. A2 `B0541647` stopped at the launch supervisor, 0/39. A4 `E6DDC9A6` stopped at the private-files helper after prebuild, 0/31. Both drained with exit −1. The competing historical writer remains Unknown.

## Repair and review

[Repair](repair.md) · [Review](review.md)

The reviewed workflow change (`D8837672`) reserves the supervisor and private-files targets separately. A later writer starts on a shared target only after its actual private copy and writer handback. Native lock refusal stays in force. Workflow Coordination independently reviewed the two boundaries.

## Verification

[Verification](verification.md)

A2-R2 passed 39/39, master `41067A0E`, with 984/984 pins matched and separately verified handbacks `04537646` and `F47018D5`. A4-R2 passed 31/31, master `E55871C0`, with supervisor handback `89C7769D` and later private-files handback `370E20A6`. Both carrier terminals were zero and drained. A2 was still visible when A4 was admitted after shared release, but the sample did not establish native overlap.

## History

2027-01-01 — Warden opened and closed the single dispatch issue at 13:27 UTC after verified handbacks and adoption of the workflow rule. Final-source suite acceptance remained separate.
