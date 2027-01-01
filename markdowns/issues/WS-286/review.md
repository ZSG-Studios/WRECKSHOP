# Review

[Overview](README.md)

2027-01-01 · Toolchains' read-only audit found one reference to the absent compatibility file and no current producer. During integration, Toolchains compared the modified source against the exact preimage and verified that reinserting the retired branch reproduced the original bytes. The existing scan, supported Windows compatibility exceptions, duplicate and missing exception accounting, and all other source and toolchain checks remain in place.

## 2027-01-01 — Build · Dependencies independent review

Static review passed on baseline `eb71d739`. The installed `target_source.lua` SHA-256 is `02F815ACE3D4F5533DA651720465474DD84F3887834FA559248044681BE6B979`. The diff removes only the ten-line branch shown in [Repair](repair.md). The legacy file is absent and the current tool sources contain no remaining reference to it. The supported Windows exceptions, occurrence counts and substantive pin and name checks are intact.

The [build-target runner](../../../tools/pipeline/domains/build/target.lua) still maps `source-names` to the source module. The [registered case](../../../tools/tests/suites/build-target/cases/source-names.json) still requires an empty findings list across tracked and untracked sources. After MAIN releases the exact Windows inputs, the decisive proof is one passing offline `build-target/source-names` case with matching source-set pins and successful case and supervisor receipts. The sibling `unused-exception` case exercises its own synthetic counter and supplies separate coverage if selected.
