# WS-040 — Measure release duration from absolute timestamps

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Unknown

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The original release report gave an invalid 19,744-second interval because its timestamp representations were interpreted with different time-zone assumptions.

## Repair and review

The corrected report used absolute instants from the original terminal receipt. The validation guide recorded the offset and receipt rule. The default offline validator route could not persist its cache. The already verified interpreter and cached YAML dependency supported the same read-only validation.

## Verification

Independent review checked equivalent UTC and offset representations, refusal of a mismatched timestamp, and the corrected duration against the original 00:23:53.5853839 UTC terminal. The interval was 1744.5853839 seconds, including 1413.8159772 seconds to source installation and 330.7694067 seconds to focused verdict. The changed guides also passed the official validator, 42 local link checks and scoped whitespace checks.

## History

2026-12-29 00:34:12 UTC: Warden closed the reporting defect on the original receipt and corrected report. The invalid original duration remains preserved. No retest was needed.
