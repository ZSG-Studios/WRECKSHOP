# Repair

[Overview](README.md)

Tooling changed the workflow guidance to write patch bytes directly, check the command's difference status, and replay the patch independently before reuse. Testing & Validation reviewed the procedure.

## Source changes

Applied guidance: `markdowns/skills/tooling.md`, patch preparation. The recorded change specifies direct patch-byte output, records the comparison difference status, and requires exact forward, inverse and reapply hash checks. C1C2668E and 1202A78F identify the validator's intact and damaged input patches, respectively. They do not identify the guidance file. The historical guidance file preimage and postimage hashes are unknown.

## History

- 2026-12-29 06:19:46.127 UTC — Independent verdict, 326.127 seconds after the second report.
- 2026-12-29 06:21:06 UTC — Recorded closed. No timing improvement was measured.
