# Repair

[Overview](README.md)

J31 restored the presentation anchor by following the actual composition call into `finish_graphical_app` and checking network, play and lane order. The inventory adds exact D490–D493 source entries with `keep` disposition. Existing selectors and the 67 frozen anchors were preserved.

### Public source and patch identity

J31 installed the five checked changes below on checkpoint `f3245c0151c834cd24377821fd1f4778126f0954`, repair-set SHA-256 `6407E28DEDB69CACEF8D603C24755194725535939960697B9E888EB1384824F2`. J15 independently matched every installed postimage.

| Repo-relative source | Before → installed SHA-256 prefix | Change |
| --- | --- | --- |
| `tools/pipeline/domains/build/consumers_native/src/consumers.rs` | `14FCCAB7` → `CA1A6E84` | Require D490–D493 as exact ID, path and disposition tuples. |
| `tools/pipeline/domains/build/consumers_native/src/surfaces.rs` | `3F239AD7` → `655E4A56` | Match the presentation call and ordered helper body. Check current initial-window callers after discarding comments. |
| `tools/tests/suites/build-consumers/consumers.json` | `96A2B0CA` → `0FAFA00E` | Append the four missing source entries and preserve the previous 505 rows in order. |
| `tools/tests/suites/build-consumers/cases/commented-anchor.json` | `1B0D6DCA` → `EDB4458F` | Comment out the actual presentation and supervisor calls and require their findings. |
| `tools/tests/suites/build-consumers/cases/consumer-row-removed.json` | `C18DE8DD` → `519CCDD9` | Remove the new entries in descending index order and assert the exact missing and unlisted findings. |

The verifier now checks the code that actually composes presentation instead of expecting the previous inline instructions. Registry and fixture changes cover the four newly included sources without changing the suite's selector count. The installed match is source evidence. The ordinary terminal remains a separate requirement.
