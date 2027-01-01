# Repair

[Overview](README.md)

2027-01-01. The Client producer and launcher collector retain the passive timing records. The collector includes the associated clock TSV in capture custody and the Client fails capture when the required clock trace cannot be written. Gameplay deadlines and original dispatch behavior are the comparison baseline.

## Source changes

The applied correction spans [clock production](../../../game/client/play/clock.rs) `AA55783271682F079B1F16B1A4A20D8A11C382E25869774423463246677F6EE7`, [capture failure handling](../../../game/client/play/capture.rs) `E1792A1D746F42914410B3005B32E2FF1F781E451E9A8A3D67721EE88142181E`, and [launcher collection](../../../tools/pipeline/domains/launch/collection.lua) `9B178CBE428013AB4C3ADC805D048D70FDC66ED498AE6AF2F696AB1BFE9A9C63`. The collector copies the companion clock trace into the original captured role evidence. Capture propagates a required trace-write failure. The [capture-failure case](../../../game/client/play/cases/capture/a_failed_clock_trace_fails_the_capture.rs) is pinned by source `914831683B8677127E225F07F5BBB63350F0CE9E217AF98A3B5CDE45524A4F74`. The earlier clock-omitting file revision and exact passive Winit patch identity are Unknown. The applied trace correction measures the failure path. It leaves attribution and on-time live settlement to original evidence.
