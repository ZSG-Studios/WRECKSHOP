# Repair

[Overview](README.md)

## Recorded finding and cause

Historical audit intervals mixed consecutive recorded rows with a separate omitted tool observation, obscuring the actual delay.

## Recorded correction

Warden corrected the intervals to 255 and 151 seconds, retained the omitted 22:11 observation separately, and recorded the next actual 187-second delay. Workflow Coordination independently reviewed the correction and installed workflow guidance. The reviewed historical workflow guidance required consecutive logged UTC observations; it did not invent missed passes.

## Record date

2027-01-01: Preserved from the issue overview without changing original evidence scope. Applicable historical dates and identities remain in the overview and verification record.

## Public change references

Applied historical guidance: `.agents/skills/wreckshop-workflow/SKILL.md`; associated durable procedure: `markdowns/team.md`. The correction used consecutive recorded UTC rows and kept omitted observations separate; it did not introduce a new scheduling authority. Exact before/after guidance hashes and the original safe diff hunk: Unknown in the checked closure. The historical record-row correction was independently checked at revision `514206316272f87f36adf7be711e82b1d9e206b3`. The immutable closure receipt `E7A0A041E1A3D8C258AA7F0C35C2E8DDAC663FE6E2232430085CDEB573920AF7` binds the 7/7 correction review. Operational history is summarized in this folder; no local operational file is a public dependency.
