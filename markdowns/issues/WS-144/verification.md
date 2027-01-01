# Verification

[Overview](README.md)

## Original results and remaining checks

MAIN closure requires both control_publication_never_shows_a_partial_file passing on the qualifying correction and credited Full run 5 passing step 29: control-8.json applied; host_control sequence=8 read, receipt and written; bad-worker-reply fixture fired; no issuer stop line. Run 3 is diagnostic only and gives no credit. A step-29 failure keeps this open. Exact matching publication-test terminal and credited run-5 result: Unknown. Trigger: qualifying WS-256 offline controls and on-time Host controls, then existing eligible run 5. Independent closure: Unknown.

Existing proof grouping: the original-to-proof reconciliation dated 2027-01-01 keeps this issue's distinct offline and live witnesses; no unrelated result supplies closure. Changed bytes invalidate only affected review and proof, not unchanged original evidence.

## Dated evidence record

- 2027-01-01: Migrated the preserved public register intake into this dedicated page. No new execution or closure. Earlier intake dates and evidence identities remain below. Where not stated, the original finding date is Unknown.

### Preserved prior intake

| ID | Original finding | Owner | Prior progress and requirements |
| --- | --- | --- | --- |
| WS-144 | NET90 Full11 failed step 29 at the bad-worker-reply Host control without an exact failure tick or category. | Daybreak | Depends on WS-256. MAIN closing rule: the cause is recorded as not determinable and the row closes only when (1) `control_publication_never_shows_a_partial_file` (draft EB61E068) passes and (2) credited Full run 5 passes step 29 with `control-8.json` applied, `host_control sequence=8` read, receipt and written, the `bad-worker-reply` fixture fired and no issuer stop line. Run 3 gives no credit. A failure at step 29 in either keeps it open. One candidate race (a control file visible while being written) is removed in the current code. Earlier: DB141 installed passive failure-category diagnostics and passed 22 inert checks. The original failure cause is unknown. Require a fresh eligible diagnostic with current pins and preserve original worker and Full gates. WS-249 is ruled out as the cause (MAIN accepted, from the retained Full11 logs and `launcher.json` BD5EF1C8, run `2026-12-29_10-56-58-s1-full11`). The cause is still unknown; Full run 3 stays a diagnostic for it. |

## G2C publication-control reconciliation · 2027-01-01

The retained ordinary Windows run `C66C272E-8A46-44E1-82DC-1E6E41AD0F38` passed `native-rust-server/control-publication-never-shows-a-partial-file`. Original leaf SHA-256 `EA878CC9EE166D820C74BE34413033A23CF005EF5A411EAF5E6678A1604C6BA3` records a non-diagnostic pass with harness `A061E5E9`. The current case `EB61E068`, declaration `3A2EF82D`, selector `2BAE7F7A` and affected publication dependencies `50EF0309`, `0F539E20`, `6BA523F9` match the retained inputs. Independent Daybreak Evidence readback reconfirmed these identities on 2027-01-01. The control covers refusal when a pending file already exists, preservation of its bytes with no final file, and successful publication of complete bytes without pending residue.

This supersedes the earlier Unknown result for this exact offline publication control only. No new test execution occurred. WS-256's remaining applicable hold-window outcomes and credited Full run 5 step 29 evidence remain outstanding: `control-8.json` applied, `host_control sequence=8` read, receipt and written, the `bad-worker-reply` fixture fired, and no issuer stop line. Run 3 has no acceptance credit, and the original Full11 cause remains not determinable. A step-29 failure keeps the issue open. Reuse this offline witness only while the affected inputs match; changed inputs require matching review and proof under MAIN release.
