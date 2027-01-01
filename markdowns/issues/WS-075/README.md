# WS-075 — Preserve exact client trial patch bytes

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Toolchains

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The projected postimage of the client profile trial patch differed from its approved bytes after line-ending normalization.

## Repair and review

TC21 preserved the original line endings and exact unchanged bytes. PF48 independently replayed the four hunks forward and backward and recovered the original preimage. The review covered the normal, incompatible, and normal-restoration client stages.

## Verification

The corrected projection E73A11D1 passed independent replay and static parsing. Six inert profile checks distinguished the expected fields from missing or changed ones. Warden closed this finding at byte-projection scope. Actual matched client profile, strict-frame, and timing proof remained under [WS-003](../WS-003/README.md).

## History

- 2026-12-29 — PF47 found the mismatch at 02:41:59.994 UTC. TC21 corrected it at 02:44:10.538. PF48 independently replayed it at 02:46:36.211, preserving the earlier rejected normalization. Warden closed it at 02:47:26.
