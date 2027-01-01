# WS-290 — Website stages the repository documentation index

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Studio · Editor

**Next** After J30 reviews the installed source pair and MAIN releases the Windows checks, run build-website and verify receipt freshness against a fresh offline website build.

## Finding

At revision eb71d739 the website build copies and records the entire documents directory. Astro reads the homepage and guide tree, so staging documents/README.md adds a repository-only file to the build inputs and makes its edits invalidate the receipt.

## Repair and review

The installed native producer and receipt consumer use the same ordered document roots, documents/index.md and documents/guides. The repository index, public routes, npm pins and artifact checks remain in place. J30 independent review is pending.

## Verification

Source readback matched both updated inventories. The offline suite and fresh production receipt are pending. A receipt produced with the former documents root must not qualify as fresh under the narrower inventory.

## History

- 2027-01-01 · Studio · Editor identified the staging redundancy and installed the paired source change.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
