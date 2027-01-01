# WS-208 — Bind the native Rust pin in guarded notices fixtures

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Awaiting prerequisite
**Owner** Tooling & Builds
**Next** After the WS-002 prerequisite releases ordinary P3, match the guarded notices and inherited-settings receipts to final inputs.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The isolated native stub lacked `native.reference_pin`, so `build-target/notices-starts-cargo-guarded` failed in ordinary run `039A3916`.

## Repair and review

The fixture in `tools/pipeline/domains/build/target_cargo.lua` supplies `native.reference_pin` through the checked Rust binding (SHA-256 1C87FDC10E115284A6BB4424A77A978AE1B25CD6572A86B73D50F4DDDF747C5A). The guarded notices check compares Cargo's actual target with the current metadata and keeps the locked offline tree check.

## Verification

Ordinary Windows B12 D6EBD867 passed 91 cases on its recorded inputs, including `notices-starts-cargo-guarded` and `inherited-settings`. Match both focused receipts to their own final inputs now. Admit any affected focused check under its own MAIN release when stable. Keep WS-002 as the prerequisite for remaining full ordinary P3 coverage. Final ordinary P3 acceptance and independent closure are Unknown.

## History

2027-01-01 — Prior register entry preserved below in its original order. Earlier dispositions describe the evidence then available.

MAIN: E-RERUN covers only affected suites; the complete pass on the final bytes comes after WS-002, and this waits for it. Earlier: MAIN: "full ordinary P3" is met when every registered case in the pass has a passing result on the final bytes, in FULL-PASS or in the reruns. Propose after the reruns. Earlier: FIXED, UNPROVED. The stub is patched in `build/target_cargo.lua`. Run that case with `build-target/inherited-settings`, then full ordinary P3.
