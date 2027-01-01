# Repair

[Overview](README.md)

2026-12-31 — The [projection repair](../../../tools/pipeline/domains/gameplay/trial/projection.lua) requires request ID zero for setup Take and a positive ID for a movement outcome. Both trial fixtures now use the actual setup value instead of a positive substitute.

## Applied changes

Applied on the Client-reviewed projection at `tools/pipeline/domains/gameplay/trial/projection.lua`, recorded as `7E63BB68`. The matching test inputs live in `tools/tests/suites/gameplay-trial-sources/cases/`: the zero and impaired setup-Take nonzero-request descriptors and the zero and impaired setup-Take movement-zero-request descriptors. The correction aligns the authored fixtures with the Host's setup value. The full historical SHA-256 of the projection, the exact pre-fix identity and the four historical descriptor digests are Unknown.
