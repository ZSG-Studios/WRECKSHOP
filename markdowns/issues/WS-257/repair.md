# Repair

[Overview](README.md)

**2027-01-01** Keep the last complete line and reject a malformed or unbound remainder. Never manufacture a complete observation or footer from a prefix. Preserve the full original byte digest for both collector and reviewer.

## Patch and source record

**Installed source references.** `tools/pipeline/domains/gameplay/session/sources.lua` (`6ED53DB8`) provides `torn_client_row` and invokes it only after determining the retained complete prefix on the killed-client route. `tools/pipeline/domains/gameplay/session/rejoin_collection.lua` (`9FFDCAC2`) and `tools/pipeline/domains/gameplay/session/review.lua` (`E84F646D`) bind the same original capture. The control implementation is `tools/pipeline/domains/gameplay/session/review_controls.lua` (`7D3082CC`), registered under `tools/tests/suites/gameplay-rejoin/suite.json`. Individual uninterrupted-writer changes were not required by the observed reader defect. Exact preimage of the final grouped parser and both caller changes is Unknown.

The two installed reader boundaries are `read_client_capture` in `tools/pipeline/domains/gameplay/session/rejoin_collection.lua` and `read_original_b_capture` in `tools/pipeline/domains/gameplay/session/review.lua`. Both delegate to the same bounded parser in `tools/pipeline/domains/gameplay/session/sources.lua`. Only an actual original killed B:1 in one of the two crash variants qualifies. Completed captures, other roles and concurrent replacement continue through strict complete-row handling.
