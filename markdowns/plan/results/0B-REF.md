# 0B-REF · Stage 0 Rust scalar movement

**Stage 0 passed on Windows x64 LLVM.** This result covers the Rust scalar exchange in the isolated worker. The nine-language checks also support D-15. The later [0B-REF requirements](../acceptance.md#native-and-guest-foundation) remain separate.

## Earlier revisions

| Tested revision | Observation | Limit |
| --- | --- | --- |
| `99df447a2b15b6af4abed1862ae94848843417de` | Independent review matched the seven direct modules, two adapter export lists, legacy input refusals and rebuilt Rust control. The Rust bridge mutation returned steps 6 instead of 5 and the worker reported `V1: wrong reply`. Restoring the bridge recovered all 51 ordered IDs. | Historical rename evidence only. D-15 retains the source scan classifications. |
| Same revision, 2026-12-28 04:08:22 UTC | The ABI command exited 0. Independent comparison matched nine guest logs and child identities, the worker build, 69 worker test names and one CLI test name. It confirmed 494 executions across 86 distinct IDs. | The enclosing script failed its summary match. Preserve that failure separately from the verified command result. |
| `16579e2249925fcfe8a403123b8dcb2e58040e49` | Earlier bridge logs corroborated the wrong-reply diagnostic and restored counts. | Historical control only. Its scan expectations do not establish the current source inventory. |
| `c5899dbaedadee5725ff674e33ebb7b0b9a63b8c` | Workspace test at 2026-12-28 08:40:35 UTC exited 0 with 152 named tests, none ignored or filtered. Receipt SHA-256 `173DB95B3FD9B704364EF64C5F95FB4DF5FC7AD4E8BCDD1B6F80927CB559D484`. | Unit and CLI evidence. A separate worker run must exercise the guest. |
| `500460510a4aa31cfe638d52a4787134cc4f9d1d` | Default build at 2026-12-28 09:00:35 UTC exited 0 for `x86_64-pc-windows-gnullvm`. Worker SHA-256 `7D6B553D1DF034F264FEC3D015D678C17846BAF5186341D474D932FA5CAEF793`. | Build identity only. The preceding 90-check target receipt was reused without a rerun. Compare the actual worker used by each command before attributing results. |
| Same revision, 2026-12-28 09:13:05 UTC | The production rebuild compiled both adapters once. All nine guest receipts and output digests matched. Each guest completed 51 ordered cases with 16 accepts, 35 refusals and 35 recoveries. Matrix SHA-256 `347A44D7D7A747A06C59849ECBD79AC2CFD157E167A31CBE045597B82241341C`. | The package worker SHA-256 was `4CBFFE8C1D072A07324E6D0D9B010C4DBA8A7BF67494943638FBAD7100FC8BA6`. It differs from the workspace worker above. |
| Same revision, 09:49:47 UTC | A second rebuild compiled both adapters and matched all nine original module and payload pairs and case sequences. Matrix SHA-256 `DC6A1146D0AF69C4A4EAD1811D7378AC81F73725EAF1432D5E5A7DA38136387F`. | These guest results do not establish the 35 additional worker-only cases. |
| Same revision, separately reviewed controls | The two-page Rust control met its expected refusal. The revised diagnostic checks produced all 27 expected outcomes. | The earlier assertion failure remains recorded. These scoped verdicts do not establish the final ABI run. |
| `426640b603ecb8b525235901eb4770e70b9e3bfc` | On workspace worker `7D6B553D…`, the Rust guest before and after the altered copy completed the same ordered V1–V16 and R1–R35 cases with 16 accepts, 35 refusals and 35 recoveries. The altered copy exited 1 with `V1: wrong reply [48, 2, 7, 3, 100, 0, 0, 0, 6, 1, 0, 0]`. Original inputs were unchanged. | The altered module SHA-256 was `43F3ACDF6924C84F6D6155E3EFB860AE289DC190CB46BD7158C2BC85C0E9D5BB`. This checks the bridge on this revision only. |

## Independently reviewed Windows results

Clean revision `00d6965973e778cb08a6d18c05eb1a3ad56b3054`, default features, `x86_64-pc-windows-gnullvm`. The author compiled this record from retained results. An independent reviewer checked the named outcomes and artifact identities.

| Observation on 2026-12-28 UTC | Result | Receipt SHA-256 |
| --- | --- | --- |
| Workspace test, 11:38:24 | 152 exact names across six executables, none ignored, failed or filtered | `4CCB940F5BD0B243159F9C76E746ABE7618DE845172541F9AE571243AE856005` |
| Rust movement guest | V1–V16 and R1–R35 in order, 16 accepts, 35 refusals and 35 successful recoveries | `28308486FE3657A06171D6F79F34B771BFAC268C3D8507988C7E5DAEF807E379` |
| Warm ABI run, 11:44:06 | 494 of 494 case executions across 86 distinct IDs. All 69 worker test names and one CLI name matched separately. The managed tick count was 51. Both adapters were reused. | `8C1C2CB7849DF815B9E1C83C94E4A814F2FE29AC9A5A60A089062E66B84283B4` |
| Rebuilt matrix, 11:51:19 | Both adapters compiled. All nine guests reproduced their ordered outcomes and matched the warm and ABI module and payload digests. | `9819E70329A0A673497D60657FE9E3E1172B5E86400815BC66CBA70440EB2C3C` |

The ABI count is nine guests × 51 cases plus 35 worker-only cases. The 35 recoveries per guest bring each guest to 86 exchanges without adding case IDs. A recording error after the warm run affected the report only. The launcher exited 0 once.

The earlier two-page control applies to the matching packaged image. The other 27 diagnostic outcomes apply only to the reviewed implementation, compiler and contract inputs. They were separate fixtures. K1 covers continuity from host counters only. Worker-owned checkpoint storage remains unverified.

## Packaged worker bridge diagnostic

**C5 passed on 28 December 2026 at 15:17 UTC.** The earlier workspace
result at `426640b6` applies only to worker `7D6B553D…`. The first
attempt to arrange the package check stopped before execution and supplied
no verdict. A separate run on clean revision
`9f517cfe1db3193097df858f1ea208931a45b128` used the package worker
from the [verified pair](D-15.md) without replacing the workspace binary.

| Input or result | SHA-256 |
| --- | --- |
| Packaged worker | `4CBFFE8C1D072A07324E6D0D9B010C4DBA8A7BF67494943638FBAD7100FC8BA6` |
| Original Rust guest | `E021F151A74279092C013135199D3E117999BE477A75E6BE4EB80B36BF0F7ED5` |
| Disposable control | `43F3ACDF6924C84F6D6155E3EFB860AE289DC190CB46BD7158C2BC85C0E9D5BB` |
| Terminal result | `637A23BF4D03C0651E07E47626AD00666C261588BC72300FEEBE5E771AB69C0C` |

The original guest passed V1–V16 and R1–R35 in order both before and
after the control. Each run recorded 16 accepts, 35 refusals and 35
recoveries. The control returned six steps instead of five. The worker
exited 1 with the expected `V1: wrong reply` diagnostic. The enclosing
run exited 0. Independent review matched all six inputs and nine output
and harness digests, the recorded command, both ordered logs and the exact
refusal. The two positive runs repeat the same 51 IDs.

## Reproduction and interpretation

Freeze expected cases before discovery. On clean local main use the Windows Xmake tasks `build`, `test`, `check-addon movement-rust`, `abi` and a rebuilt `check` with populated offline caches. Compare the recorded guest, module, payload and worker digests with the exact run under review. Assess both 48-byte little-endian records against independent expectations for masks 0–7, limits and invalid inputs. A Rust refusal must return zero, preserve all 64 bytes and permit the next valid exchange. Keep named N1–N8 outcomes, missing-case controls and independent decisions separate from aggregate counts.

## Limits

No Linux or macOS result is established here. Live host, GPU, multiplayer and installed behavior remain unverified by these fixtures. Hidden-field replies, replay and stale generations require the stage 1 host validator. Grouped widths 1, 4 and 16 with an invalid final record, Luau intent, independently built C++ and managed guests and the remaining worker checks belong to later 0B-REF coverage.
