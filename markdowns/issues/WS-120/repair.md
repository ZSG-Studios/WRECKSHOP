# Repair

[Overview](README.md)

Test Infrastructure added the omitted contact selector helper to the layout inventory. After the original fixture copy omitted a suite sibling, the repaired case copied all 20 registered layout descriptors before the control mutations.

### Public source and patch identity

The historical TI84 one-entry inventory patch changed checked bytes `DC2E519F` → `40593E32`. The public portable helper is [tools/pipeline/domains/launch/contact.lua](../../../tools/pipeline/domains/launch/contact.lua). The installed follow-up control `50FA60EF` in [layout-inputs-stale.lua](../../../tools/tests/suites/discovery/cases/layout-inputs-stale.lua) resolved the incomplete copy seen in the initial failed run. It copies all 20 registered layout descriptors, checks the real contact helper's receipt pin, then makes a same-named decoy and separately changes the exact helper.

This binds staleness to the source that the selected layout route actually reads. The applied follow-up was verified on the L120R release at `6cef4912`. The exact commit introducing the successor control is **Unknown**.
