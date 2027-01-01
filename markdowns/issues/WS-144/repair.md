# Repair

[Overview](README.md)

## Public patch and source references

Applied state: passive diagnostics installed; publication-race correction recorded in current code. Exact diagnostic and atomic-publication script paths, revision and checked before/after source identities are Unknown in the retained issue intake. EB61E068 is the recorded publication-control draft identity, not enough to reconstruct the implementation diff. Rationale: avoid exposing a partial control file and retain safe failure attribution without asserting that this race caused Full11. No new hunk is fabricated; the original cause remains not determinable.

2027-01-01: Added source/application references from the retained scoped disposition. This documentation update changes no implementation and grants no new proof. The original correction, review and dated evidence remain below.

## Recorded correction and scope

DB141 installed passive failure-category diagnostics and passed 22 inert checks. Current code removes one candidate race: a control file becoming visible while still being written. That correction does not establish that the race caused Full11. MAIN accepted that WS-249 is not the cause, based on retained Full11 logs and launcher identity BD5EF1C8. Depends on WS-256. Publication-control draft identity: EB61E068. Final combined source digest and independent review of it: Unknown.

## Dated source record

- 2027-01-01: Migrated the preserved public register intake into this dedicated page. No new execution or closure. Earlier intake dates and evidence identities remain below. Where not stated, the original finding date is Unknown.

### Preserved prior intake

| ID | Original finding | Owner | Prior progress and requirements |
| --- | --- | --- | --- |
| WS-144 | NET90 Full11 failed step 29 at the bad-worker-reply Host control without an exact failure tick or category. | Daybreak | Depends on WS-256. MAIN closing rule: the cause is recorded as not determinable and the row closes only when (1) `control_publication_never_shows_a_partial_file` (draft EB61E068) passes and (2) credited Full run 5 passes step 29 with `control-8.json` applied, `host_control sequence=8` read, receipt and written, the `bad-worker-reply` fixture fired and no issuer stop line. Run 3 gives no credit. A failure at step 29 in either keeps it open. One candidate race (a control file visible while being written) is removed in the current code. Earlier: DB141 installed passive failure-category diagnostics and passed 22 inert checks. The original failure cause is unknown. Require a fresh eligible diagnostic with current pins and preserve original worker and Full gates. WS-249 is ruled out as the cause (MAIN accepted, from the retained Full11 logs and `launcher.json` BD5EF1C8, run `2026-12-29_10-56-58-s1-full11`). The cause is still unknown; Full run 3 stays a diagnostic for it. |
