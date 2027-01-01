# WS-205 — Refresh Windows build-target fixtures and start inventory

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Awaiting prerequisite
**Owner** Tooling & Builds
**Next** After the WS-002 prerequisite releases ordinary P3, requalify the affected B11 and B12 selectors on final inputs.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

P3G7-W first case `build-target/source-names` refused two literals naming the retired Microsoft Windows toolchain target at `history_cases.rs:80` and `:98`, including the historical fixture's pinned JSON.

## Repair and review

The history fixture uses a single current Windows target for both operands in `tools/pipeline/domains/build/consumers_native/src/history_cases.rs` (SHA-256 368630E4CE7CC0C5359DD0475104A014ECE448D4BEA471DDEC4C7CF9BE2A77C0). Build and Testing corrected stale Rust start rows and retained strict real-call discovery and planted refusals. Static review matched 57 starts. The earlier public recurrence came from the issue text itself. Its description preserves the failure while keeping the retired spelling out of eligible source text.

## Verification

The ordinary Windows B12 result D6EBD867 passed 91 cases, including `source-names`, `rust-starts-listed` and `rust-start-planted`, on its recorded inputs. The B11 result 3057E8DF passed ten selections, including `upstream-check-staleness`, on its recorded inputs. The later consumer-inventory and Markdown changes require a final applicability check for the broad source reader and the shared history helper.

The affected focused checks are eligible for their own MAIN release once the actual source-reader and helper inputs are stable. WS-002 remains the prerequisite for the remaining full ordinary P3 obligation. Final ordinary P3 acceptance and independent closure are Unknown.

## History

2027-01-01 — Prior register entry preserved below in its original order. Earlier dispositions describe the evidence then available.

MAIN: E-RERUN covers only affected suites; the complete pass on the final bytes comes after WS-002, and this waits for it. Earlier: MAIN: "full ordinary P3" is met when every registered case in the pass has a passing result on the final bytes, in FULL-PASS or in the reruns. `build-target/source-names` goes into the rerun list, because it reads `markdowns/`. Propose after the reruns. Earlier: Preserve `12E3F1BD` master `769A72EC`, failed leaf `DC38D31F`, selection `9B4EB7FC`, stdout `6677E6AE` and operator `8AB8FA72`. Xmake PID 8104 exited -1 at 23:54:46.0676187 UTC. Zero passed, one failed, 1,224 unstarted. Require ordinary source-names and build-run-history/upstream-check-staleness proof followed by full ordinary P3 completion. Preserve P2 prefix and previous WS-202/204 closures. Adjacent review confirmed stale `rust-starts-listed` inventory and two non-call false positives: a local declaration and a standalone quoted assertion. Build postimages `9423F104`/`A2E94BB3`, TI `FA08DB4C`/`67309BD2`; independent static readback matched exactly 57 starts with no unused, missing or duplicate entries. Require actual `rust-starts-listed` and `rust-start-planted` alongside the source and history cases and full ordinary P3. D104-WS205-BUILD8 `34797F5B` failed its first source-names case because the public issue row itself repeated that retired target spelling at `markdowns/issues.md:76`. Preserve original operator `8812578C` and stdout `529D20DD`. The public row now describes the target without repeating its spelling; the exact original is retained in local evidence. All later selectors were unstarted. G9 recovery roster control `C8952433` covered all 38 master rows and three refusals; full reader `FEC6A396` verified original claim `300AC8B4`, the isolated selection-2 refusal and 37 post-run files. P1G9R1-W passed both admissions and started native Xmake. Its separate startup fixture failure is WS-207. Ordinary P3 remains due.
