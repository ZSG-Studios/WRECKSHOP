# N0-REG — Layout checks and test discovery

**N0-REG passed on Windows x64 LLVM.** The result
tracks workspace, worker, addon and experience discovery against the frozen
inventory. Missing fixtures, unexplained additions, duplicates and omissions
must fail. Changes to consumed inputs invalidate dependent evidence. An
unrelated change preserves matching evidence. N0 is a prerequisite.
See [delivery order](../delivery.md#first-run-and-parallel-work) and
[acceptance](../acceptance.md#native-and-guest-foundation).

## Historical Windows x64 evidence

The historical target was `x86_64-pc-windows-gnu`. D-10 specifies
`x86_64-pc-windows-gnullvm` for the final Windows qualification. D-22
specifies nine movement selectors.

| Evidence | Tested source revision | Authorship | Independent review |
| --- | --- | --- | --- |
| N0 baseline, `2026-12-27_18-20-59` UTC | `60096fead7d2bc00bab2cf8d62c8fdbbeab1507f` | Baseline execution | Matched clean workspace receipts, named test results, discovery and catalog counts |
| Nine-selector registry proof, `2026-12-27_22-50-26` UTC | `c98bf57d5f6903fb2d3c1a253c472f0b4eb72fd9` | Registry execution | Matched the frozen inventory to original logs, receipts and inputs, then repeated layout, workspace tests and the Rust fixture with the existing cache |

The N0 baseline returned exit 0 for doctor, layout and run history. Layout
named 11 historical fixtures. Checkout build, tests, guest checks and catalog
inspection completed with nine named tests, 11 of 11 fixture passes and 12
catalog lines. The [historical N0 receipts](N0.md#historical-workspace-and-fixture-outcomes)
account for every selected test and package before D-22.

| Check | Selected | Executed | Passed | Failed | Ignored or skipped | Receipt (UTC run), exit |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| Workspace tests | 9 | 9 | 9 | 0 | 0 ignored, 0 filtered | `workspace/test` `2026-12-27_18-24-19-n0`, 0 |
| Movement package checks | 11 | 11 | 11 | 0 | 0 blocked or skipped packages | `workspace/addons` `2026-12-27_18-24-23-n0`, 0 |

The workspace receipt SHA-256 is
`CC09010AA39FD56A6DE98C7737E97987B3798D33797BFAE33EE9754ECEFCEA6F`.
The package receipt SHA-256 is
`DDEEB757D506EAB0488FC5023F5F699BF66E9FE73E56ADE776F216A93F6C2134`.
The package counts describe selected packages and their child receipts.

The nine-selector run used a clean tree for its positive checks. Its
`tools/tests/expected.psd1` Git blob was
`820ee69ffa11e98a0337be161701959ac0788212`. Offline setup, doctor, layout,
run history, workspace tests, build and the rebuilt guest matrix completed
successfully. The restored checks retained their named counts and matching
receipts.

| Clean evidence | UTC run ID | Selected | Executed | Passed | Ignored | Failed |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Discovery | `2026-12-27_22-54-12-s02-10-layout` | 61 | 61 | 61 | 0 | 0 |
| Workspace tests, 16 host and six worker | `2026-12-27_22-55-39-s02-10-test` | 22 | 22 | 22 | 0 | 0 |
| Rebuilt guest matrix, one fixture per package | `2026-12-27_22-57-19-s02-11-check` | 9 | 9 | 9 | 0 | 0 |

The clean build receipt was `2026-12-27_22-57-02-s02-10-build`. The inventory
listed 63 checks. Catalog output matched the ten frozen lines in order,
starting with `movement`, then the variants `movement-assemblyscript`,
`movement-c`, `movement-c3`, `movement-cpp`, `movement-csharp`,
`movement-luau`, `movement-odin`, `movement-rust` and `movement-zig`.
The C# package loaded its addon, gameplay and managed SDK assemblies in that
order. Guest observations cover fixture execution through the worker.

## Reviewed historical controls

| Control | Observed result |
| --- | --- |
| Discovery roster | `missing-source`, `missing-member`, `missing-suite`, `duplicate-case`, `result-unexpected` and `test-ignored-extra` each passed as named discovery controls in the 61-case run. |
| Remove the Zig movement validation suite | The independent reviewer deleted `addons/zig/movement/tests/validation.toml`. Layout exited 1 with `inventory: missing input addons/zig/movement/tests/validation.toml`. The file was restored and layout then passed 61 of 61. |
| Missing Rust component | Doctor exited 1 with `Missing Rust component bin/rustc.exe`. Setup and doctor completed after restoring the tool. |
| Failing and ignored tests | The launcher named the failing `runtime::addon_host::tests::s02_fails` and refused the unlisted ignored `runtime::addon_host::tests::sneaky`. |
| Remove the size and link checks in separate runs | The size change failed `definition_files_stop_at_the_size_limit` and `definition_reads_stop_one_byte_past_the_limit`. The link change failed `links_below_the_package_root_are_refused`. |
| Plant a type error | Build reported `E0308`, wrote a `fail` receipt and `stale` identified `receipt result fail`. |
| Wrong guest reply and unknown selector | The Luau fixture reported `move and contact: unexpected reply`. `check-addon movement-nope` reported `unknown addon movement-nope` without creating a run folder. |
| Changed consumed header | Changing `sdk/abi/abi.h` made discovery and the C, C++, C# and Luau receipts stale. The check rebuilt the Luau runtime and reused the .NET runtime. |
| Unrelated change | A change to `README.md` kept all nine matching package receipts current and reused both runtimes. |

The failing-test and two guard-removal runs stopped before the six worker
tests. Those omitted executions remain visible in the negative-run evidence.
The earlier intermittent receipt failure appeared during
`test-ignored-extra`. A separate reproduction isolated the launcher’s
32-bit disk-use calculation and verified the fix at `97b10cdd`. The exact
cause of the original unretained failure remains unconfirmed.

## Historical Windows LLVM evidence

The Windows LLVM run used clean source
`16579e2249925fcfe8a403123b8dcb2e58040e49`,
`x86_64-pc-windows-gnullvm`, and Rust 1.101.0 (`4fe83d837`).
Doctor reported LLVM 23.1.6. The workspace build and tests used default
features. The expected-inventory Git blob was
`eb4e6737dff42346e1c9cdc31c4d6acc7a0cecf4`. The frozen case sheet SHA-256 was
`06AA22A0B9A54E2D488592CCA1ED142EF42A9937FFD6F26771AC614D826CC10C`.

The build and test execution role recorded the cold checks and continuation.
An independent engine reviewer matched the launcher receipts, frozen names,
test outputs and artifact identities on that revision.

| Check | Command through `tools/xmake.ps1` (run label omitted) | Receipt or retained observation | Selected / executed / passed |
| --- | --- | --- | --- |
| Discovery | `--keep=40 layout` | `2026-12-28_05-43-02-s0-b-cold-1-b4a`, exit 0 | 86 / 86 / 86, zero failed or skipped |
| Workspace tests | `--offline --keep=40 test` | `2026-12-28_05-53-04-s0-b-cold-1-b6-test`, exit 0 | 152 / 152 / 152, zero failed, ignored or filtered |
| Catalog (Steam feature with Steam absent) | `--offline --steam catalog` | B8, 2026-12-28 06:05:49 UTC, exit 0 | Ten exact lines in the order shown above |
| Restored guest fixtures | `--offline --keep=40 check` | `2026-12-28_06-30-14-s0-b-resume-1-b12`, exit 0 | 9 / 9 / 9, zero blocked or failed |
| Rebuilt guest fixtures | `--offline --keep=40 --rebuild check` | `2026-12-28_06-31-02-s0-b-resume-1-b12-c2`, exit 0 | 9 / 9 / 9, zero blocked or failed |

The 152 cases matched the frozen names once each in six binaries:
`wreckshop` 26, `wreckshop_worker` 69, `world` 21,
`wreckshop_dotnet_pack` 32, `wreckshop_world` 3 and `cli` 1. The planted
`sneaky` case produced the ignored and unexpected diagnostics and exit 1.
There were 153 reported cases, with 152 passed and one ignored in that
intentional failure. Both clean guest matrices matched all nine child
receipts and each child's ordered fixture cases. The B12 Luau wrong-reply
control failed at worker case `V1`, returning step 6 where step 5 was
expected. The rebuilt matrix compiled both guest runtimes and reproduced
all 11 recorded export identities. Guest execution here covers worker
fixtures. The Steam-feature catalog result is separate from default
catalog commands tracked under CORE-00.

| Evidence identity | SHA-256 |
| --- | --- |
| B4a discovery receipt | `7D662B6A3FCA8D563801F669A7CC882E2841FACDDEC6E168B109361B0E8CB1D2` |
| B6 workspace test receipt, including six test binaries | `FB1EC864597D685AA19B97897B9FEA054405C8315212EC7D8D8925961FD9E723` |
| B10 default build receipt, `2026-12-28_06-10-13-s0-b-cold-1-b10` | `10AD67A3907804331AF63450A4B5A3287F65B975B164367709FF25774F259B64` |
| B12 restored guest matrix receipt | `391C542165A5E09531C5DF2EB6C8F8F0AD1007D738A2936EEF28D169408F30A3` |
| B12 rebuilt guest matrix receipt | `131471D93405404FC0FFB81B1EFC97323FD6FFC9A7F623FEE6F4FC5921B8CCDE` |
| B12a target receipt, `2026-12-28_06-32-23-s0-b-resume-1-b12a-target`, 110/110 | `84D4B828542992C400D7BAC6DE416026CDDC146392CA476B89B0F6ED6177AB2E` |
| Default host at B10 and B12a | `63928864F4EC4FACB5A4029752BDAC7AE867E91D52825767913D7690982DE353` |
| B10 workspace worker | `B2D92C7B4FA332833DA6358E7B3F2B75E8E11C734AEFBD2F194769B9C31E2F57` |
| B12a worker matching the rebuilt guest matrix | `1BECCF7C520420994A9DFC82516FF83678F3A1FE5274DE33DCA10B103ED3A3BC` |

Both historical N0 reference windows were independently verified on
`60096fead7d2bc00bab2cf8d62c8fdbbeab1507f`. The reviewed baseline is
in [N0](N0.md).

## Current main evidence and pending checks

The revised inventory for main
`75ac6fe24845aa219565317ec1e8922078b32012` freezes 90 target cases
(83 source and seven installed), 86 discovery cases, 152 workspace tests,
nine guest fixtures and ten catalog lines. The 110-target evidence above
belongs to the earlier tested revision.

The independently reviewed pre-removal target
`2026-12-28_07-43-07-main-b13-before` executed all 90 cases on main.
It returned exit 1 with 87 passes and exactly the three expected failures:
`installed-names` identified the retired GNU toolchain and five archives,
and `program-host` and `program-worker` identified the old binaries'
runtime imports and stack reservation. All 83 source cases passed.
Receipt SHA-256
`9151888726C22720A8106AD8CCA8578D59101FEF5BB638F9B7C1651CE03EE04F`.
This is a completed negative control. Subsequent post-removal results follow.

### Observed main results

| Tested source revision | Check | Observed result and UTC run |
| --- | --- | --- |
| `6e4b63d1332effe316b9bf78622f9c6e4718aabf` | First post-removal target | 89/90, exit 1, `rust-starts-listed` alone failed. All seven installed cases passed. `2026-12-28_08-17-14-main-ready`. |
| `c5899dbaedadee5725ff674e33ebb7b0b9a63b8c` | Corrected build and target | Build `2026-12-28_08-24-47-main-fixed`, target `2026-12-28_08-25-18-main-fixed`. Target 90/90 (83 source, seven installed), including the scanner's planted control. |
| Same revision | Workspace tests | `2026-12-28_08-40-35-main-verified`. All 152 names passed once, zero failed, ignored or filtered. The internal catalog comparison passed all ten rows. |
| Same revision, with the pending guide edit | Discovery | `2026-12-28_08-47-05-main-discovery`. All 86 names passed, including `receipt-replaced-whole`. Review matched the recorded inputs after committing the guide edit. |
| `500460510a4aa31cfe638d52a4787134cc4f9d1d` | Restored default pair and target | Build `2026-12-28_09-24-57-main-repair`, target `2026-12-28_09-25-14-main-repair`, 90/90. The workspace build replaced the standalone packer with its workspace version. A package-only build restored the verified standalone packer before the consumer checks. |
| Same revision | Offline warm workspace test and guest check | `2026-12-28_09-49-50-z-warm` passed 152 tests and the ten-row built-in catalog. `2026-12-28_09-51-46-z-warm` passed nine guest fixtures using cached runtimes. |
| Same revision | Rebuilt and restored guest fixtures | `2026-12-28_09-13-05-main-nine` and `2026-12-28_09-49-47-g4-r14b-check` each passed 9/9. Both runtimes compiled in each run. The worker-only and paired build receipts identify distinct artifacts. |
| `426640b603ecb8b525235901eb4770e70b9e3bfc` | Current guest reuse and consumers | Testing verified the nine rebuilt guest child receipts and artifacts still current. `2026-12-28_10-00-13-r0-w15-built` passed 7/7, then `2026-12-28_10-00-42-r0-w15-light` passed 71/71 without skips and selected that built receipt. |

The 152-case split matches the six binaries listed in the historical LLVM
section. The W14 standalone F3 catalog passed the ten-row list, exact
movement description and expected unknown-selector failure. The corrected
W15 startup runs independently matched 40/40 including the external
catalog case. See [CORE-00](CORE-00.md#observations-on-local-main).

| Key receipt | SHA-256 |
| --- | --- |
| Corrected W13 target | `834331C8F5D06FCEFFA3B20638F704EE2D3AA5E7FDCC812D320BC51565A57396` |
| W13 workspace test | `173DB95B3FD9B704364EF64C5F95FB4DF5FC7AD4E8BCDD1B6F80927CB559D484` |
| W13 discovery | `4B970DC87C51A6C6EAB53C0485C945BFC2705A79334625481B90572470484645` |
| W14 restored target | `64072972CB16F0F1CCC532DF1E2D6AE7539DBEBA3F7093ADA21B716A3B4C42CE` |
| W14 restored guest matrix | `DC6A1146D0AF69C4A4EAD1811D7378AC81F73725EAF1432D5E5A7DA38136387F` |
| W15 built consumers | `6DF769F47F15F636E0DF0C42B6B09321E85DA1514DE62FF4EC0D752FCCDEBF4E` |
| W15 light consumers | `BAEB2D7D8C54D0211C13F8D312D8DB555E68F452D5A2188F21CFD2AC5D6A6755` |

The earlier LLVM frozen revision also has reviewed failed and restored
product evidence for the named failing test, ignored case, size and link
guards, and the `E0308` type error. Its stale pass reported restored
individual receipts current and preserved `receipt result fail` for
planted attempts. These results stay at `16579e22`. The earlier GNU
changed-header refresh and unrelated-change reuse remain at `c98bf57d`.

### Final Windows LLVM evidence on main

The tested source was clean main `00d6965973e778cb08a6d18c05eb1a3ad56b3054`.
Testing and build roles recorded the checks below. The independent reviewer
matched the exact frozen names, receipt identities and scoped outcomes.

| Check | UTC receipt run | Observed result | Receipt SHA-256 |
| --- | --- | --- | --- |
| Discovery | `2026-12-28_11-33-47-main-final-tools` | 86/86 named cases and all 23 registered Xmake commands | `35792D6486861982B0B0AA8FA3F6306421A70702AC7D66482487193FA272D77F` |
| Default workspace build | `2026-12-28_11-37-42-final-base` | Exit 0 | `427761DDB617161CFCFE241E46107D2D7752279F40CDE350D988843FEED9FFD4` |
| Workspace tests after build | `2026-12-28_11-38-24-final-base` | 152/152 across the same six groups, zero failed, ignored or filtered. Ten internal catalog rows matched. | `4CCB940F5BD0B243159F9C76E746ABE7618DE845172541F9AE571243AE856005` |
| Worker ABI | `2026-12-28_11-44-06-final-abi` | 494 executions across 86 distinct IDs. All nine guests ran 51 ordered cases each, and 35 named native cases ran once. | `8C1C2CB7849DF815B9E1C83C94E4A814F2FE29AC9A5A60A089062E66B84283B4` |
| Warm guest matrix | `2026-12-28_11-46-47-final-warm` | 9/9, both runtimes reused | `D284AD49D2F1006AE1DC1FC8BCC26C8B3A841D1A626E7AFAE941D33B5C801A3D` |
| Forced guest matrix | `2026-12-28_11-51-19-final-c2` | 9/9, both runtimes rebuilt, all nine child and export identities matched | `9819E70329A0A673497D60657FE9E3E1172B5E86400815BC66CBA70440EB2C3C` |
| Package target | `2026-12-28_11-54-58-pair-q122-1` | 90/90, 83 source and seven installed | `9F1149F884564F883C2D7FD07990D0060126DB75E85DF84DC05BB83E2BD6ED62` |
| Built consumers | `2026-12-28_12-04-08-final-r0-built` | 7/7, including the expected refusals | `036CE880BF18D53DB67B5C0ECE068D945BCE31227187F100E1E71D60C76C7EA8` |
| Consumer discovery | `2026-12-28_12-04-52-final-r0-light` | 71/71 in frozen order, zero skipped, bound exactly once to the fresh built receipt above | `35F1AF1E90A981A374DACC0C9D849C8152F8A655D497A5545955FEE318CBE764` |

The consumer checks retained the previously frozen order and matched the
exact current case sets. Both retired movement selectors exited 1 with
their exact unknown-builtin diagnostics and no fallback. The standalone
current catalog confirmed ten entries and the expected unknown-selector
refusal. See [CORE-00](CORE-00.md#final-windows-llvm-evidence).

The package target used host SHA-256
`BFF7658FDCEBD107E3F15C745131E8C44ECE723594E7DAF70AA840A63DA619B6`
and worker SHA-256
`4CBFFE8C1D072A07324E6D0D9B010C4DBA8A7BF67494943638FBAD7100FC8BA6`.
The later consumer runs used the default workspace build pair, host
`CCF34C28048EB82CDCE422C83FF88ED37239496D6F58DB38C309CEA9C4FA893C`
and worker
`7D6B553D1DF034F264FEC3D015D678C17846BAF5186341D474D932FA5CAEF793`.
The two pairs have separate receipt identities.

The stale report contained all 13 required current rows: workspace build,
test, target, the forced matrix worker build and all nine guest receipts.
The initial reader stopped before compatibility checks because a receiptless
header-control parent printed after the real Luau result. The corrected
reader accounted for that exact independent fixture row separately and
selected the same 13 real receipts. The subsequent compatibility run
completed 19/19 named checks, eight successful commands and eleven expected
refusals, with no skips. Its completion marker SHA-256 was
`9D108FAF5CC61F2D6AE338F9FC1FA7C82D04961E3E23940DB5E06C603170FC1D`.
The result covers direct and adapter exports, old guest and payload
refusals, and the source and built symbol controls.

The isolated header control was archived under the shared SDK ABI evidence
subject with its original digest
`6D57C5F0870B6370F9AE54E77C577F47F05F5BB44FE55509C188858898431302`.
The forced Luau child remained the latest real package receipt. The fixture
demonstrated header-driven Luau recompilation, unrelated-change reuse
and restoration of module bytes. The regenerated Luau stamp contained
both original values in reverse key order. Its bytes differed from the
original. Production stamps and modules stayed unchanged.

The sanitized N0 baseline was independently reviewed. Record durable
document review and the local documentation commit separately from the tested SHA.

## Post-record inventory

The reviewed eleven-file result set landed in `1e710a14`. Removing
each expected entry in turn made the inventory comparison fail. The
review covered the sanitized N0, N0-REG, R0, 0A, CORE-00, 0B-REF,
D-10, D-15, D-22, clean setup and the Stage 0 plans.

After the guidance update at
`9f517cfe1db3193097df858f1ea208931a45b128`, independent review matched
the predeclared orders and actual logs for the following four suites.
Each selected, executed and passed every expected case with zero skips.

| Suite | Cases | Receipt SHA-256 |
| --- | ---: | --- |
| Layout | 86 | `F5E52AE6F608C6F6D08958D4D297803DEA3EFE95EB492A7AC686ED167D3DE159` |
| Built consumers | 7 | `9895D1B723BE3A4710C80109EE25CCCBE4CB45B078336BD272FC0359805EBC7B` |
| Light consumers | 71 | `42F1D4A8D22967F06F60D034792531A4EE68E8C4928B12ECE69DFAB3D2D38293` |
| Workspace target | 90 | `8C4CD7706AB53113018E1E056D9A546018D60B1B10CCDEF561E9C79C1D4A7A85` |

The light run referenced the exact built receipt once. All 19 individual
receipts were current. The aggregate matrix has no independent input
list. Review matched its digest, nine children and same-run worker.
The [packaged worker check](0B-REF.md#packaged-worker-bridge-diagnostic)
completed separately. For later documentation revisions, repeat layout,
check the eleven entries and refresh affected suites on clean main.
A missing record keeps its check open.

Stable public operation IDs remain pending. The Windows link control above
records the guard-removal test. Platform-specific linked-file coverage
remains open for Linux. Installed SDK discovery is tracked under R5, N4
and REL-01. This record carries no live host, GPU or multiplayer verdict.
