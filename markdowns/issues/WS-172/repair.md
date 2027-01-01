# Repair

[Overview](README.md)

The shared matcher now checks every supplied cardinality independently in both the outer case row and its nested counts object, for progress and final results. Otherwise valid rows with omitted cardinalities still pass. The late test change added the missing nested contradiction assertion to the progress branch without adding a selector.

## Applied registry and control

[registry.lua](../../../tools/pipeline/core/registry.lua) applies the shared `matches_case` validation at progress and final result time. The checked repaired SHA-256 was `E064F62CDFDDD35C8ACD8089B7C7D6CDF7ECB9F0070BA68C455A4710C1CDD464`. The standalone original registry preimage is Unknown in the cited closure.

[contract_registry.lua](../../../tools/pipeline/domains/verification/contract_registry.lua) had a reviewed pre-control SHA-256 `5F39065D6470797A7E1CEFA4E90609633B64F73E68E06D0F8552499B1D40EF94`. The applied successor (recorded digest prefix `60D3D3CB`) adds the missing nested contradiction at progress time. For each checked count, the control restores the top-level count to one, leaves its nested count at zero and requires progress refusal. Both final-validation refusals and the sparse positive remain. The existing [failed-case selector](../../../tools/tests/suites/verification-contract/cases/failed-case.json) is unchanged.
