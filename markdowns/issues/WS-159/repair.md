# Repair

[Overview](README.md)

Release QA's 2026-12-29 review found that a locally initialized zero could shadow the process exit status through the wrapper calls. The correction captures the child process status directly, binds the result to that invocation's launcher, skips success-only collection on failure, and returns the original signed native status. The adopted operator was `7BE1C3EB`.

## Source changes

The adopted operational script has reviewed SHA-256 `7BE1C3EBCFB006A57F24CDF4BC326EF4D868F366971EB72169E8435FDD98FA8B`. The exact reviewed product-source references were [tools/pipeline/core/commands.lua](../../../tools/pipeline/core/commands.lua) `94333095`, [tools/pipeline/core/launch.lua](../../../tools/pipeline/core/launch.lua) `7B40EF53`, and [tools/pipeline/domains/launch/status.lua](../../../tools/pipeline/domains/launch/status.lua) `0ACA254A`. These files bind the failure result and its status; the adopted outer script carried the exit across the process boundary. The historical independent review verifies adoption and exact failure behavior. The public path or commit containing the original outer-script patch is unknown.
