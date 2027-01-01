# Repair

[Overview](README.md)

2026-12-31 — Use a Windows directory junction, verify its actual destination before use and removal, and restore the ordinary package directory. The fixture must preserve the experience manifest and propagate cleanup failures.

## Original failure

Four build-target cases and linked-package depended on unreliable Windows directory-link creation and cleanup. Earlier failures B5ED0F4E and 092F9059 and junction diagnostic C7C3B68A documented the shared primitive. A permissions cause is Unknown.

## Applied changes

Applied for the five Windows checks. `tools/pipeline/backends/windows/ancestry_fixture.lua` (5FA9D1A3, lines 40–45 and 65–91) checks the directory target after junction creation and again before removal. `tools/pipeline/domains/build/target_tools.lua` (DC0F9357) covers the build fixtures. `tools/pipeline/domains/launch/startup_packages.lua` (A2ED2C18, lines 67–140) checks the package bytes through the junction and propagates restoration failures. Preimage digests Unknown. The later Windows helper B937675D differs from the historical helper, so its bytes cannot be certified by the earlier startup result.
