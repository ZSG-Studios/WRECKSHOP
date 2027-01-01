# WS-054 — Accept valid Xmake fixture names during teardown

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Voice, with Tooling review

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The isolated fixture children exited zero, but teardown refused valid Xmake template filenames. The retained plan had 1,997 rows and 43 distinct pinned template names that failed the safe-name grammar. The refusal occurred before deletion and was not a duplicate-row fault.

## Repair and review

Tooling narrowed the filename guard while preserving the other metadata and ownership checks. Voice installed the independently reviewed pair `3DCDA32D` and `5EA7D3D4` after the prior writer released. Independent review covered the 43 former refusals, scoped positives and additional negative controls.

## Verification

Warden checked the installed source and test hashes and the original registered synthetic lifecycle result: exit zero, 10 ordered groups, zero warnings and 15.472 seconds. Closure applies to that guard and fixture scope. The retained teardown ticket and tree were preserved, and [WS-049](../WS-049/README.md) was separate.

## History

2026-12-29 01:29 UTC. Closed 546.670 seconds after the original failure. The original teardown refusal remains part of [WS-039](../WS-039/README.md).

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
