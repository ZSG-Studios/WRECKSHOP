# Repair

[Overview](README.md)

2026-12-29 11:48:24 UTC. Engine Suites separated the workspace producer outputs from the preserved role publications after the precheck refusal. The recovery verified the retained publications and then issued the server, normal client and incompatible-client producers in order. Final primary publication matched the new normal client.

## Applied change and source references

The applied change was to the publication precheck and producer sequence. It compared preserved role images to their own publication records, and attributed raw workspace changes to the workspace producer before granting the next role build. A difference in the raw workspace artifact no longer blocked the role build by virtue of comparing artifacts from different producers. Publication identity checks continued at each role boundary.

The original Engine Suites review identifies revision `514206316272f87f36adf7be711e82b1d9e206b3`, the frozen `Cargo.toml`, and input inventory `F862E026B744A531FCFAE9C5B937B1F8A4E8A87771FAB80CE6A975A4D10E583D`. It also verified the historical role producer identified as `roles.ps1`. Its exact repo-relative path and any patch or before/after script identities for the precheck recovery are **Unknown** in the retained release. The recovery was applied in the verified EN72 publication chain.
