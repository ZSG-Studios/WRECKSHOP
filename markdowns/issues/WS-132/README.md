# WS-132 — Preserve the worker trace footer and refuse partial records

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Test Infrastructure

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The D31 occurrence read failed. SH41 subsequently reported a mismatch at the terminal footer, and WW15 found that the reader could accept an original whose final line lacked its newline terminator.

## Repair and review

TI92 installed the tuple reader, focused cases and reader registration with postimages ACE5FBFD, DC82DCE4 and C786D5CA. The projection returns numbered completions and retains the terminal footer in the hashed original. Worker Evidence independently checked the corrected behavior in WW16 (E489605A). Runtime Packaging independently corroborated installed custody.

## Verification

The Full6 worker original 07916D5C yielded exactly 3,651 numbered completions. The footer remained in the original and outside the completion list. Both genuine-shape positives and both missing-terminator negatives passed. A changed file with its old digest failed the digest check first. A correctly pinned file with a missing terminator failed the completeness check. Installed proof 9EB30AD9BA991E2A378D8027EE1A680713557881E7B69F194C546F9D77C5DCAE covers the reader repair. D31 paired live proof remained separate.

## History

- 2026-12-29 02:29:06.813 UTC — D31 occurrence read failed. SH41 recorded the footer mismatch at 09:18:32 UTC.
- 2026-12-29 09:24:13.126 UTC — WW15 found the missing-terminator gap. WW16 finished independent proof at 09:26:54.367 UTC.
- 2026-12-29 09:28:33.803 UTC — TI92 installed the repair. The focused pass followed at 09:28:45.033 UTC, 613.034 seconds after the SH41 report.
- 2026-12-29 09:34:46 UTC — Warden recorded the scoped closure.
