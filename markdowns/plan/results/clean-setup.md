# Windows x64 setup and validation

**Result ID** clean-setup
**Author** Tooling & Builds
**Independent evidence reviewer** Release QA

The Windows x64 LLVM checks used separate data roots in the same main checkout. The cold online root began with only its registration record. The offline cache-only root began with a verified cache and an empty build target, before any installation. Each root generated its own tools, build outputs and validation receipts.

| Check | Cold online | Offline cache-only |
| --- | --- | --- |
| Setup | Passed at 6e4b63d1. Downloaded and independently verified all 21 pinned archives. | Passed at c5899dba. Seeded 1,535 verified cache files and completed setup without downloads. |
| Doctor and layout | Passed at c5899dba. All 86 layout cases passed. | Passed at c5899dba. All 86 layout cases passed. |
| Workspace build | Passed at 50046051 with an empty Cargo cache and target at build start. | Passed at c5899dba with no expanded registry sources or build outputs at build start. |
| Workspace tests and built-in catalog | Passed at 50046051. All 152 named tests passed, and the built-in catalog matched ten entries in order. | Passed at c5899dba. All 152 named tests passed, and the built-in catalog matched ten entries in order. |
| Standalone catalog | Passed at 50046051. All ten entries matched in order. | Passed at 50046051. All ten entries matched in order. |
| Movement guests | Passed at 50046051. All nine language fixtures, including C# and Luau, completed. | Passed at 50046051. All nine language fixtures, including C# and Luau, completed without downloads. |

The revision at c5899dba changed only target-test expectations, which the cold online setup did not use. The revision at 50046051 changed only repository guidance. The build checks verified both executable hashes and slot-local Cargo source and target paths. The test checks matched every expected name, with zero failed, ignored or filtered cases. Each guest fixture ran the same 51 ordered wire cases and verified 86 exchanges, comprising 16 accepted requests, 35 refusals and 35 successful recoveries. The worker, modules and payloads were verified against their receipts. These guest results cover the shared worker fixture. Live client and server execution require separate checks.

## Missing archive control

At 6e4b63d1, offline setup with the pinned Zig archive deliberately omitted exited with code 1 and reported “Missing offline archive zig-x86_64-windows-0.17.1.zip”. It made no download and did not install Zig. A separate initial cache-only attempt stopped at a Zig cache rename error. The successful cache-only result above came from a fresh root, with its own verified inputs.

## Warm offline validation

At 50046051, the populated online root passed a separate offline build, workspace test and movement guest check. The build restored the exact accepted workspace executable pair without compilation or downloads. All 152 named Rust tests and the ten-entry built-in catalog comparison passed. All nine movement guests passed the same 51 ordered wire cases and 86 exchanges per language. Worker, module and payload hashes matched the preceding online guest check. The Luau and .NET runtime modules were both reused.

## Headless startup

The earlier cache-only run at 50046051 passed 39 of 40 cases. Its blank headless launch matched all nine expected stdout lines. The catalog-elsewhere observer stopped before launching its child because it selected an in-checkout working directory.

The corrected observer uses an external working directory for the catalog child while keeping its temporary files and outputs in the selected data root. At 426640b6, the online-root and offline cache-only-root headless startup runs each passed all 40 cases with zero failures or skips. In each root, the blank launch matched all nine expected stdout lines and the external catalog matched all ten entries in order. Both child processes exited zero with empty stderr.

These results cover Windows x64 LLVM setup, workspace builds, functional tests, the shared movement-worker fixtures and headless startup. Graphical startup, GPU rendering, live client and server execution, other platforms and performance remain untested by these runs.

## Follow-up confirmation at 00d69659

This revision was checked with an existing installation. Readiness, all 86 layout cases and run-history validation passed. The history check covered 200 unique concurrent claims and retention boundaries.

All nine validation lifecycle cases passed, and both synthetic cleanup audits recorded successful retirement of fixture payloads with evidence retained. The managed Xmake admission cap counts four build positions in total, including the primary build, open reservations and recognized retained outputs. A populated build already covered by a reservation counts once. The cases verified refusal of an extra allocation at capacity, recovery of an existing reservation after interrupted registration, and retirement of owned outputs after the last consumer or failed setup. Linked or unowned content was preserved. Unresolved retained output kept its build position. A separate dispatch fixture passed all 15 cases, including worker-before-packer ordering and stopping when the worker fails.

The default workspace build passed, all 152 named Rust tests and the ten-entry catalog comparison passed, and the world and headless startup checks passed all 35 and 40 cases respectively. A warm movement check reused both runtime modules. A separate forced rebuild compiled both again. Each run passed all nine language fixtures with the same 51 ordered wire cases and 86 exchanges per language. Rebuilt module and payload hashes matched the warm run.

The earlier cold and cache-only setup results remain tied to their original revisions. The follow-up covers Windows x64 tooling and functional headless behavior within the scope above.
