# Repair

[Overview](README.md)

Test Infrastructure updated the layout fixture to recognize the active preparation selector and caller. The old assertion expected the retired direct preparation call.

### Applied source change

`tools/tests/suites/layout/cases/live-dispatch-targets.lua` was the sole changed source in this repair. Test Infrastructure applied `AD3EA911FB1896F39AEB5CDDB945C2A44F4A726FF90E14AB00CD642AD457DF0B` → `F75CEDAB4A2297560EEBC09B93A4109E55974AFE3A53FF2CCA7F0FC73DE02214`. The checked source snapshot went from `C4018A8A` to `7A758A8F`. The fixture matches the active launch adapter and checks the default, contact and selected-trial dispatch paths. The old direct-call expectation was removed because it no longer represented how the real caller dispatched the operation.
