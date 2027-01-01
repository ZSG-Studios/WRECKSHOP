# Repair

[Overview](README.md)

**2027-01-01** The public launcher keeps the original request, confirmation and process observation tied to a single role attempt. Read those same-attempt timestamps separately from the native Host timer and authoritative tick window.

## Patch and source record

**Installed source references.** `tools/pipeline/domains/launch/live_roles.lua` (`8F07E45E`) records the ordered replacement boundaries for the observed role attempt. The checked native holder is `tools/pipeline/domains/launch/native/holder.lua` (`7B75B40A`); its registered control at `tools/tests/suites/launch-entry/cases/role-input-holder-native.lua` moved from F fixture `5942C441` to G2C fixture `226AF03E`, adding in-flight loss and exactly-once cleanup checks. These are installed public timing and fixture changes. The precise preimage for the full launcher timing delta and the source of the remaining live delay are Unknown.
