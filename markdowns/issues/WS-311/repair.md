# Repair

[Overview](README.md)

## 2027-01-01 UTC · Generated-plan discrepancy and candidate

The original Windows Protocol run `2C54DE1D-D270-4644-8AFD-FE4BF352F25F` generated plan SHA-256 `F78242D626D3F3EF383475916CABA66F2F1ECFC8D1CE9B6E7051D2B7333C31FD`. Its `Expected.b-first-join` has `Attempt="B:1"`, `By=784`, `Xmm=100`, `Owner="A"` and `Hits=1`. `Signals.b-first-join` identifies B attempt 2 at tick 3485, and the B start and stop specify attempt 2. B:2 never started. The plan was preserved.

The early-prefix materializer in `tools/pipeline/domains/daybreak/plan.lua` copies the baseline expectation from shared stock before specializing the actual Protocol lifecycle steps and signal. Set `p.Expected["b-first-join"].Attempt="B:2"` in that existing Protocol specialization. This updates the copied metadata while preserving the stock sample and Authored A script. Leave `stock.json`, role order, timing and observations intact. The issue scope is the generated plan metadata. The separately identified value-check gap and the worker expiry require their owning review and proof.

## 2027-01-01 UTC · Scoped integration

The corrected four-page repair START returned the expected baseline with a clean zero exit and drained streams. Its terminal SHA-256 is `F24CBD33F5C1B1DDE271CF3DC2EB6E31063C264D005D3E20C9F88E4D2E7C893B`.

Integrated the reviewed one-line Protocol specialization. The planner changed from `480D0230BED8BE7AEC45EB497ACCB970E5FE48F14D43656D66ED9A810BCA5E2D` to `8863E014F2F4FD4C5C4C32A6B5628BA77177BA29140B4C4FF66971C6F7502A9A`. Added the `protocol-plan-attempt` unit `1DB7F3BCE9373AA1C858ACE65FAB8A31ACDAE5E44045E44F6C7200CDC740E538` and its descriptor `A07286330E532A4F4C396E5254DD6A4CB9DC46ECA1BEABDFA6A23CADC514286F`. The planner and unit passed parse-only checks. The unit calls the production planner in separate Protocol and EarlyMovement roots and compares the actual serialized outputs, including the copied attempt, passive role, common A script and cutoff. QA Release owns suite wiring and Build & Tooling owns selected input collection. No fixture ran during integration.
