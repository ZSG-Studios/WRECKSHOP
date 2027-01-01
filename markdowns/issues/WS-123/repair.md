# Repair

[Overview](README.md)

Tooling & Builds corrected the early-to-closed comparison so array-wrapped early capture references, peer references and script digests fail the scalar boundary.

### Public source and patch identity

The historical early-snapshot delta `83869F1C746F55FFBC89B368381D479F198C36F8CF1E3CF44B1066D2EA416CF0` changed two closure functions across the contact scenario and presenter test scripts. Independently checked replay postimages were `DC0B1E22` for the scenario and `C68913F2` for the presenter case. The fix validates the types of early fields before comparing them to the closed projection, and the test changes wrap one field at a time.

The portable contact route is inspectable in [live.lua](../../../tools/pipeline/domains/gameplay/contact/live.lua), [lifecycle.lua](../../../tools/pipeline/domains/gameplay/contact/lifecycle.lua), and [checks.lua](../../../tools/pipeline/domains/gameplay/contact/checks.lua). The exact portable migration commit and replay preimage hashes are **Unknown** in this public record. The integrated offline behavior was verified by the D104-CUST caller and closed-prefix controls.
