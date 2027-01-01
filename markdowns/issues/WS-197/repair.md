# Repair

[Overview](README.md)

Test Infrastructure made the inventory comparison reuse the first manifest read. A parsed table is usable, a failed read is recorded explicitly, and only an unchecked entry falls back to parsing. This preserves the independent missing-identity diagnostic.

### Applied source change

`tools/pipeline/domains/verification/discovery/inventory.lua` changed from `40ABD89120B84382836A58EC89A583DD4718ABF34381B9F1AFE37007F37A2F8A` to `0BC92615AA53B554A7B5B5588FA0F8F01D90C908B50E3CF43FAC41BA83C0E158`. Test Infrastructure installed the fix to reuse manifest read results in package and experience checks. A parsed table is compared directly, a known failed read is carried as `false`, and only `nil` triggers a first read. This prevents a second copy of the same reader error while keeping the separate missing-identity finding.

The later installed `C6176708DAD1DFB34CE73D51505D178B04580B438CD75845477B93EFC4FFA440` retained the read-once behavior and added [WS-199](../WS-199/README.md)’s path check. The closure evidence records the later integrated generation.
