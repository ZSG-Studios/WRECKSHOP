# WS-144 — Full step 29 failure attribution

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Awaiting prerequisite

**Owner** Daybreak

**Next** After WS-256 qualifies and MAIN releases the eligible credited Full run 5, verify step 29 with exact control-8 application; retain the matching G2C offline publication pass.

## Finding

NET90 Full11 failed step 29 at the bad-worker-reply Host control without an exact failure tick or category. The original cause is not determinable from retained evidence.

## Repair and review

DB141 installed passive failure-category diagnostics and passed 22 inert checks. Current code removes one candidate race: a control file becoming visible while still being written. That correction does not establish that the race caused Full11. MAIN accepted that WS-249 is not the cause, based on retained Full11 logs and launcher identity BD5EF1C8. Depends on WS-256. Publication-control draft identity: EB61E068. Final combined source digest and independent review of it: Unknown.

## Verification

The retained ordinary G2C run `C66C272E-8A46-44E1-82DC-1E6E41AD0F38` passed `native-rust-server/control-publication-never-shows-a-partial-file`; original non-diagnostic leaf `EA878CC9` matches the current affected publication inputs. See [Verification](verification.md) for the exact receipt and input binding. This supplies the offline publication witness only.

MAIN closure still requires credited Full run 5 passing step 29: control-8.json applied; host_control sequence=8 read, receipt and written; bad-worker-reply fixture fired; no issuer stop line. Run 3 is diagnostic only and gives no credit. A step-29 failure keeps this open. Credited run-5 result: Unknown. Trigger: qualifying WS-256 offline controls and on-time Host controls, then the existing eligible run 5 under exact MAIN release. Independent closure: Unknown. The original Full11 cause remains not determinable.

Existing proof grouping: the original-to-proof reconciliation dated 2027-01-01 keeps this issue's distinct offline and live witnesses; no unrelated result supplies closure. Changed bytes invalidate only affected review and proof, not unchanged original evidence.

## History

- 2027-01-01: Migrated the preserved public register intake into this dedicated page. No new execution or closure. Earlier intake dates and evidence identities remain below. Where not stated, the original finding date is Unknown.
- 2027-01-01: Reconciled the retained G2C publication-control pass `EA878CC9` with unchanged affected inputs. This supersedes the earlier Unknown offline result without a new test run. WS-256 and credited Full run 5 evidence remain required; the original failure attribution and live gates are unchanged.

### Preserved prior intake

| ID | Original finding | Owner | Prior progress and requirements |
| --- | --- | --- | --- |
| WS-144 | NET90 Full11 failed step 29 at the bad-worker-reply Host control without an exact failure tick or category. | Daybreak | Depends on WS-256. MAIN closing rule: the cause is recorded as not determinable and the row closes only when (1) `control_publication_never_shows_a_partial_file` (draft EB61E068) passes and (2) credited Full run 5 passes step 29 with `control-8.json` applied, `host_control sequence=8` read, receipt and written, the `bad-worker-reply` fixture fired and no issuer stop line. Run 3 gives no credit. A failure at step 29 in either keeps it open. One candidate race (a control file visible while being written) is removed in the current code. Earlier: DB141 installed passive failure-category diagnostics and passed 22 inert checks. The original failure cause is unknown. Require a fresh eligible diagnostic with current pins and preserve original worker and Full gates. WS-249 is ruled out as the cause (MAIN accepted, from the retained Full11 logs and `launcher.json` BD5EF1C8, run `2026-12-29_10-56-58-s1-full11`). The cause is still unknown; Full run 3 stays a diagnostic for it. |

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
