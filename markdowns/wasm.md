# Wasm addon tooling

The [creator SDK](../sdk/README.md) contains the ABI and runtime adapters.
Use the [language index](../sdk/languages/README.md) to find all nine
package IDs, their build profiles and the [C# SDK source](../sdk/languages/csharp/).
The [WESL guide](../sdk/shaders/README.md) covers package placement and
planned rendering support.

Use the [workspace setup](skills/tooling.md#bootstrap-and-transition) from
the checkout root. Windows x64 is the first verification target. Stage
the pinned archives and locked Cargo inputs before offline work. Include
the selected guest SDKs and runtimes. For hosts without a built-in SDK
archive supply independent `GuestToolRecords` as described in the
[build guide](../tools/pipeline/domains/build/README.md#bootstrap).
Keep the tools local to this checkout and independent of `old/`.

```text
xmake ws --offline setup
xmake ws --offline doctor
xmake ws list
xmake ws --offline check-addon movement-csharp
xmake ws --offline --label=physics-fix --keep=5 check-addon movement-rust
xmake ws --offline --language=c3 check
xmake ws --offline --language=rust,cpp,csharp,luau check
xmake ws --offline check
```

`addons` builds the selected examples. `check` also builds the Wasmtime worker and runs the movement test. Both accept the display names or IDs from [the catalog](../tools/pipeline/domains/build/catalog.json). The alias `cs` also works. Omitting `--language` selects all nine. `--rebuild` forces the selected shared runtimes to recompile. For authorized downloads follow the [setup options](skills/tooling.md#choose-the-smallest-relevant-command). The separate [cache-only bootstrap proof](plan/audit.md#build-readiness) starts without installed tools or prior build output.

## Independent packages

With prepared dependencies, select the [registered Rust guest](../tools/tests/suites/native-guests/cases/rust-shared-abi-v2.json)
using `xmake ws --offline test-case native-guests/rust-shared-abi-v2`.
Use `xmake ws --offline test-suite native-guests` for all nine. Inspect
the per-case worker log, payload identity and all 51 checked exchanges.
The [Rust walkthrough](../documents/guides/check-an-addon.md) shows where
to find the worker and run receipts. Each of the 35 refusals requires a
successful recovery check.
Use `check-addon movement-<id>` for the separate package command with
the exact language ID from `list`.
For example, `xmake ws --offline check-addon movement-cpp` selects just
the C++ example and checks it with the worker using cached inputs. Keep
the exact project directory and package ID when invoking a compatibility
adapter.

Each package has an `addon.toml` and a `tests/validation.toml`. The launcher
checks the fixed fixture declarations against the package ID, language, realm profiles, version
`0.1.0`, source directory `shared/src` and suite `movement-abi-v2`. Keep the
exact assignment syntax shown in the [Rust manifest](../addons/rust/movement/addon.toml).
This is a fixture check. It does not load arbitrary TOML packages.

## Languages

| Language | Example | Compiler or runtime |
| --- | --- | --- |
| Rust | [addon.rs](../addons/rust/movement/shared/src/addon.rs) | Rust 1.101.0 for `wasm32-unknown-unknown` |
| C | [addon.c](../addons/c/movement/shared/src/addon.c) | WASI SDK 35.0 Clang, C17 |
| C++ | [addon.cpp](../addons/cpp/movement/shared/src/addon.cpp) | WASI SDK 35.0 Clang++, C++23 |
| Zig | [addon.zig](../addons/zig/movement/shared/src/addon.zig) | Zig 0.17.1 for `wasm32-freestanding` |
| Odin | [addon.odin](../addons/odin/movement/shared/src/addon.odin) | Odin dev-2026-12a for `freestanding_wasm32` |
| C3 | [addon.c3](../addons/c3/movement/shared/src/addon.c3) | [C3](https://c3-lang.org/faq/) 0.8.7 for [`wasm32`](https://c3-lang.org/build-your-project/project-config/) |
| AssemblyScript | [addon.ts](../addons/assemblyscript/movement/shared/src/addon.ts) | [asc](https://www.assemblyscript.org/compiler.html) 0.28.21, static buffer |
| C# | [addon.cs](../addons/csharp/movement/shared/src/addon.cs) | .NET SDK 11.0.101, Mono WASI 11.0.1 |
| Luau | [addon.luau](../addons/luau/movement/shared/src/addon.luau) | Luau 0.751 compiler and matching VM |

The first seven produce standalone Wasm modules with no host imports. The
other two pair a payload with a runtime compiled to Wasm. Mono WASI runs
the C# bundle and the Luau VM runs bytecode. Each guest has its own Wasmtime store.
Node is a build tool. Only use Luau bytecode produced by the pinned compiler
from trusted source for these local checks.

WASI SDK 35.0 is the pinned Windows x64 baseline for C, C++, the Luau VM
and the custom C# reactor. The managed build still uses .NET SDK 11.0.101
and Mono WASI 11.0.1. The upstream Mono build defaults to SDK 33. WRECKSHOP
invokes the project-pinned Clang and sysroot for its reactor link.

All four affected guests passed on Windows x64 with SDK 35.0 on 31 December
2026. Each passed all 51 worker checks. The C# build also generated its
headers, linked Mono statically and passed the packer's image check, and the
worker accepted its final imports. This applies to the recorded inputs in
run `24D4EC91`, whose `result.json` has SHA-256
`A27F61CAD92A61F5C45AB913E7BB4AE8FF67D626E34542B104B991D3535465AF`.
A later change to the worker, guests or build tools needs a fresh run.

Both forms follow the planned [Wasm gameplay boundary](plan/core.md#wasm-gameplay-boundary).
The same versioned public C ABI applies in editor play, on clients and on
servers, including for first-party gameplay. Packages containing only data,
assets or WESL need no Wasm module. The checks here exercise movement ABI v2
in the worker. They do not verify live gameplay or shader execution.

## Files and builds

- [Windows Rust pins](../tools/pipeline/backends/windows/rust.json) and [package pins](../tools/pipeline/backends/windows/packages.json) track archive URLs and hashes in Git. Setup verifies cached or downloaded archives before extraction. Official portable compiler distributions live in `.data/tools/`. The Windows Cargo shims compile from [Rust source](../tools/windows/zig.rs).
- The [runtime builders](../tools/pipeline/domains/backlog/) compile the Luau VM from pinned upstream sources. The .NET builder compiles the adapter and links Microsoft's Mono WASI libraries with the managed framework. Its [Rust packer](../tools/addons/dotnet/pack) adds the framework to the module, writes the C# bundle and checks both against the source files. WRECKSHOP's [runtime adapters](../sdk/runtimes) and [movement examples](../addons) are adapted from EGP-Wasm.
- `.data/cache/downloads/` holds archives. Cargo and Zig use their own directories under `.data/cache/`. Intermediate addon builds go to `.data/build/addons/<language>/movement/`.
- `.data/exports/addons/<language>/movement/` contains the finished module or payload. Shared runtime modules live in `.data/exports/addons/runtimes/`.

## Current launcher outputs

The [registered coordinator](../tools/pipeline/domains/backlog/guests.lua)
writes to the [master's selection directory](testing.md#outputs-and-admission).
Use `<case-id>/result.json` and `native-logs/worker-<language>/stdout.log`.
The separate package command must preserve the following original layout.

The [run history policy](organization.md#run-history) uses one timestamped
run name for the whole command. For example, after `check-addon movement-rust`,
look under `.data/logs/addons/rust/movement/<run>/` for `test.log` and
`worker.stderr`. Follow the [package producer](../tools/pipeline/domains/build/guests.lua)
and its receipt for the build and metadata evidence. The original Windows
builder used `build.log` and `validation.log` for those steps.

| Subject | Relative folder under each output root |
| --- | --- |
| Workspace build or test | `workspace/build/<run>/` or `workspace/test/<run>/` |
| Shared worker build | `game/runtime/addon-worker/build/<run>/` |
| One addon | `addons/<language>/movement/<run>/` |
| Aggregate index, including a single-addon invocation | `workspace/addons/<run>/` |

Use `.data/testing/` for staged test inputs and `.data/validation/` for
`result.json` at the same relative path. The aggregate receipt links to the
individual results and, for checks, the worker build. Read the addon receipt
and `test.log` for the fixture verdict. A build alone does not exercise a guest.
A missing or interrupted check provides no pass. Compare hashes when reusing
a finished export because later builds may replace it.

## Worker boundary

The [ABI v2 header](../sdk/abi/abi.h) defines 48-byte little-endian requests and replies. `wreck_buffer()` returns a nonzero offset to 64 private bytes. `wreck_exchange(48)` returns 48 after writing a reply in place, or zero on rejection. The worker sends each guest 16 valid requests and 35 invalid ones, with a valid exchange after every refusal, and checks every reply field. The C# check also verifies the managed tick counter, GC proof and feature mask.

The full `xmake ws --offline test-suite native-abi` route must build every guest, run these cases in each one and run the worker's own tests. Require it to name any missing, extra, repeated or out-of-order case and every guest that did not run. Match `worker-abi` in [the expected inventory](../tools/tests/expected.json). A focused ABI replay requires the original closed receipt and covers only the selected evidence.

**C# bundle.** The [adapter](../sdk/runtimes/dotnet/reactor.c) accepts one
`WRKD` version 1 payload of at most 4 MiB with 1 to 32 managed images. Each
name is 5 to 127 ASCII bytes and ends in `.dll`. The entry assembly comes
first and the rest follow in ordinal order. It refuses nonzero padding,
trailing bytes, framework names and names that differ only by case.

By default, the worker validates binary Wasm on stdin up to 64 MiB without
executing it. The explicit `--check-addon` mode is a local test harness for
the included examples. It limits fuel, time and memory, supplies only the
[profile's imports](../game/runtime/addon-worker/src/guest/wasi.rs) and gives
the guest no filesystem or network access.

The Stage 1 live movement server starts the selected Rust export in a worker.
Live execution and server permission behavior require their own session
evidence. Addon distribution remains planned.
