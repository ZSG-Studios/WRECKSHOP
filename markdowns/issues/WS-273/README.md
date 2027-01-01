# WS-273 — Repair the Windows build-consumers inventory

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** J31, with J15 independent review

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Ordinary Windows B26 `5133237B` failed its first build-consumers positive control: the client presentation anchor was stale and four Steady source files were unlisted. Zero of 71 cases completed.

## Repair and review

The repaired anchor follows the installed client presentation composition through `finish_graphical_app` and checks that the helper calls network, play and lane presentation in order. The inventory adds these exact required entries:

| ID | Source |
| --- | --- |
| D490 | `game/client/initial_window.rs` |
| D491 | `game/runtime/launch/steady_initial_start.rs` |
| D492 | `tools/pipeline/domains/launch/native/src/steady_initial.rs` |
| D493 | `tools/pipeline/domains/launch/steady_initial_window.lua` |

J15 independently verified the five installed file hashes from repair set `6407E28D` on main revision `f3245c0151c834cd24377821fd1f4778126f0954`. The following SHA-256 prefixes identify the reviewed files.

| Reviewed file | SHA-256 prefix |
| --- | --- |
| `consumers_native/src/consumers.rs` | `CA1A6E84` |
| `consumers_native/src/surfaces.rs` | `655E4A56` |
| `build-consumers/cases/commented-anchor.json` | `EDB4458F` |
| `build-consumers/cases/consumer-row-removed.json` | `519CCDD9` |
| `build-consumers/consumers.json` | `0FAFA00E` |

The installed inventory has 509 primary entries, 385 supplemental entries and 67 retained frozen anchors. The review matched the three row-removal variants and the six source comment mutations to their exact findings. Verification credit depends on the inputs used for each case. Reconcile affected consumer evidence against the installed bytes before carrying any prior result forward.

## Verification

Ordinary Windows x64 B26 `34DA61E7` passed **71/71** in registered order on the repaired inputs. Master `30C7BA6B`, selection `7E186BA4` and plan `EB5D0180` match the terminal receipt. The carrier exited 0 at 13:47:04 UTC on 2027-01-01, drained both streams, and the operator released the write reservation.

J15 independently matched all five repaired source and fixture hashes, the recorded native helper `A88AAA78` and dependency record `85EA9C32`, all 71 completed selectors and 284 case files. The positive control returned no findings, the row-removal variants matched exactly 4, 2 and 8 findings, and the comment control matched all seven expected findings. The predecessor `5133237B` remains a failed result with 0/71.

Warden independently matched master 30C7BA6B, selection 7E186BA4, plan EB5D0180 and released terminal 028114CB. All 71 requested, observed and completed cases agree in order. The positive result and both mutation controls match the recorded findings. The released B11 companion rerun passed all 10 build-run-history cases. Master E194AB56 and signed drained terminal 1216C32E match the same A88AAA78 helper and 85EA9C32 dep-info used by B26. Warden matched the original ordered selections and both release terminals. This closes the Steady inventory defect and its affected history proof. Other final-source or live requirements remain separate.

## History

- 2027-01-01 · Warden accepted the scoped B26 and B11 originals.

- Prior register entry, date **Unknown**. Keep master `33B01D6B`, selection `2406FF50`, exit `7579D171` and diagnostic `1F9499AA`. Repair the presentation anchor and four source entries. Verify the installed inventory with positive and refusal controls, ordered ordinary B26 71/71 on matching inputs, signed exit and writer handback. Reconcile affected consumer proofs on the adopted bytes. Earlier WS-267 remains closed.
- 2027-01-01. J31 installed the five-file repair, J15 independently matched it to the reviewed inputs, and ordinary verification began under the approved batch.

- 2027-01-01. Ordinary B26 passed 71/71. J15 independently joined the original execution records to the reviewed repair and handed the result to Warden.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
