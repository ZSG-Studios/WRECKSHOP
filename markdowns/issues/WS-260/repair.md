# Repair

[Overview](README.md)

2026-12-31 — The Windows path uses a native wait for the existing process handle outside scheduler registration. Repeated timed waits previously left extra registrations which could stop the poller on exit.

## Applied source

The applied Windows wait change can be reviewed in revision `dca92ed003215a5b0d636b6ec38d0a2bb7827043`. At that revision, `tools/pipeline/domains/build/process.lua` is Git blob `45a468647db5677e8001872ec005b0771fa4ea2e`, and `tools/tests/suites/layout/cases/build-wait-slices.lua` is blob `51da81718530750607f751a204502bfcd774b1f2`. The guarded wait delegates the Windows call to an unregistered coroutine so successive waits on the existing handle avoid duplicate poller registration. The registered layout fixture exercises repeated timed waits and completion.

The reviewed combined patch prefixes were `2302CBC0` and `ED6FBBA7`. The exact per-file preimage and postimage SHA-256 values from that repair batch are Unknown. The Git blobs identify preserved repository source, while the historical proof remains the one recorded in [Verification](verification.md).
