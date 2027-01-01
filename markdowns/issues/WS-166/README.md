# WS-166 — Handle empty output when hashing build inputs

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds, Packaging and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

A server build attempt failed when Xmake rejected a zero-length hash input. The original log did not name the call site. Review traced the value to an empty command stream.

## Repair and review

The hashing path distinguishes an empty stream from a missing read and supplies the digest for empty content. A diagnostic server publication exercised the correction. The guest package was refreshed separately after its input paths changed.

## Verification

Warden independently joined the ordinary server publication `69C015E7` to 4/4 checks on the exact source snapshots, including empty engine diff and untracked-file captures. The repaired path produced the genuine server publication. The earlier diagnostics remain historical.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-29 — The original zero-length failure was preserved. Diagnostic server publication and refreshed guest packaging followed.
- 2026-12-30 — Warden closed the issue at 15:42 UTC on the ordinary server publication.
