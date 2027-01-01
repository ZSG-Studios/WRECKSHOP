# Repair

[Overview](README.md)

Test Infrastructure added a duplicate physical-path check for distinct experience IDs. The registered regression keeps the valid graph, then inserts a different ID at the existing path and checks the exact duplicate-path finding.

### Applied source changes

- `tools/pipeline/domains/verification/discovery/inventory.lua` — Test Infrastructure integrated the check from `0BC92615AA53B554A7B5B5588FA0F8F01D90C908B50E3CF43FAC41BA83C0E158` to `C6176708DAD1DFB34CE73D51505D178B04580B438CD75845477B93EFC4FFA440`. Rejecting a second experience ID for the same path prevents overwriting the first record.
- `tools/tests/suites/discovery/suite.json` — the approved fixture registration changed the suite from `C9E931AB7E069B453092D2475C701DD7C90D6DCCE4D1E7CD974C33B454DE8F05` to `9C68103471440B936CBD930E9463ACF80C2A0AE6E621D6980B563F5E3EFB1F17`, preserving the first 94 positions.
- `tools/tests/suites/discovery/cases/duplicate-experience-path.lua` — new file, originally absent, landed at `E31D694B270F81E2A129BCE0BCF7DD70907AF7BC69AD9077EC78B4CABF1BCAC7`. It tests both the unchanged unique graph and a distinct ID inserted ahead of the record with the same path.
