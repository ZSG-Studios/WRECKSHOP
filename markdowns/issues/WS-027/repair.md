# Repair

[Overview](README.md)

## Original finding

The changed-only selector focused on Stage 1 rows and omitted the top workflow-reservation section, missing the recorded 22:41 and 22:54 assignments. The original failed template, 181-second gap and delayed dispatch were retained.

## Recorded correction

The corrected selector read both workflow reservations and dated product rows, preserving the delivery ledger across restart and deduplicating only verified delivery and pickup. The workflow skill was updated and its official validation passed. Exact source postimage digest: Unknown in the cited closure.

## Dated repair record

2026-12-28: missing workflow reservation recognized and corrected; independent controls and actual readback established the scoped closure. No automatic persistence or supervision while stopped was claimed. This historical correction grants no new monitoring or dispatch authority.

## Public change references

Historical workflow instruction adoption affected .agents/skills/wreckshop-workflow/SKILL.md. The corrected selector reads workflow reservations as well as dated product rows, and deduplication depends on actual verified delivery and pickup records, including after restart. This repairs the omission rather than granting unattended persistence. Exact repository-relative implementation path of the reservation selector, source revision, checked preimage/postimage and text hunk: Unknown in the cited closure. The skill's historical official validation and Coordination's independent five-snapshot receipt establish only the recorded correction and review scope. No current monitoring, scheduling or delivery behavior is inferred.
