# Verification

[Overview](README.md)

## 2027-01-01 · Offline proof pending

After J20 independently reviews the installed source and MAIN releases the exact checks, use the current Windows offline selectors:

- [gameplay-d29/full-display-input-from-closed-run](../../../tools/tests/suites/gameplay-d29/cases/full-display-input-from-closed-run.json). Exercise `record` through the existing closed-run fixture and verify the emitted path-independent receipt, digest and refusal controls.
- [layout/live-route-inputs](../../../tools/tests/suites/layout/cases/live-route-inputs.lua). Verify the live route still declares the FullDisplay input producer as a consumed source.

Bind both results to producer SHA-256 `9C237FBCC8B70C273CE1825F0F01EB743147975B82D48F08E272127FFF2C4A96`. No matching after-change result or closure is recorded. The proof scope is the module cleanup and retained offline route; any live FullDisplay result is separate.

## 2027-01-01 · B16 offline verification passed

MAIN release B16-F283 passed both selected cases in ordinary offline Windows x64 run 0505EFBF-17DD-48E2-887B-07FF2CC19ADE on main at eb71d7399093866ad031a41db1519c8a158bf0cc. The run exited 0 and both case records matched the master result. The released parse-only check compiled 24 Lua files with zero failures.

- **Closed-run fixture** — Passed 1/1. The fixture verified the path-independent file and digest receipt, all eight input fields, original plan bytes, and projected journal, identities, snapshots and cues. All ten refusal controls returned their exact expected errors and left their output files absent.
- **Live-route inventory** — Passed 1/1. The layout case retained the FullDisplay producer and exercised the import controls.

Both selection records pin the producer at SHA-256 9C237FBCC8B70C273CE1825F0F01EB743147975B82D48F08E272127FFF2C4A96. The original master result SHA-256 is EA0D28A72F64DBD4C87AFE6B65A95E931F7FCC2B1CD6A60513115CAF11BF49F3. The retained gameplay and layout leaf records have SHA-256 digests 27ED8D0D3AA1308E6188B53040311802699553E22285A8AE9002C8C6ECAD08C9 and 421891A5570177DA149C45615A4A2C2A67FE3B09FF24D882594F56FBDA7345E0, respectively.
