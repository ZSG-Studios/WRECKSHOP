# Repair

[Overview](README.md)

Rendering prepares the measurement plan. MAIN binds the profile and qualified workload before measurement. Testing & Validation owns verification. Use the existing H12/R16 limits and the [Stage 1 reference workload](../../plan/diagnostics.md#stage-1-proposed-limits-proposed).

The [paired measurement fixture](../../../tools/pipeline/domains/rendering/native/src/performance/paired_measurement_fixture.rs), [Host trace reader](../../../tools/pipeline/domains/rendering/native/src/performance/steady_host_pin.rs), [cadence reader](../../../tools/pipeline/domains/rendering/native/src/timing/cadence.rs), [pair reader](../../../tools/pipeline/domains/rendering/native/src/timing/presentation_pair.rs), and [registered descriptor](../../../tools/tests/suites/rendering-performance/cases/steady-host-trace-closure.json) matched reviewed SHA-256 prefixes 939CEFB8, F69E0678, B3E03F92, B23CBA4C and 4640BBAF respectively. World & Physics independently checked the source matches and original offline receipt. Rebind the affected proof if those inputs change.

## Source changes

The paired reader changes retain the original Host and client capture identities, validate the terminal and stream references, and keep embedded accounting bytes with their digest. The applied paired reader and synthetic fixture use this same evidence shape. Physical coverage remains a verification prerequisite. The [registered native dispatcher](../../../tools/pipeline/domains/rendering/native/src/performance.rs) and [Stage 1 diagnostics plan](../../plan/diagnostics.md#stage-1-proposed-limits-proposed) are the review points for selecting the right proof. Exact before-identities for the complete historical reader change are Unknown.
