# Wasm addon tooling

Use PowerShell 7.2 or later on Windows x64. [The launcher](../tools/wreckshop.ps1) resolves paths from its own location. A sibling EGP checkout, global SDKs and xmake are unnecessary.

```powershell
.\tools\wreckshop.ps1 setup
.\tools\wreckshop.ps1 doctor
.\tools\wreckshop.ps1 list
.\tools\wreckshop.ps1 check -Language C3
.\tools\wreckshop.ps1 check -Language Rust,'C++','C#',Luau
.\tools\wreckshop.ps1 check
```

`addons` builds the selected examples. `check` also builds the Wasmtime worker and runs the movement test. Both accept the display names or IDs from [the catalog](../tools/addons/catalog.psd1). The aliases `cs`, `js` and `ts` also work. Omitting `-Language` selects all eleven. `-Rebuild` forces the selected shared runtimes to recompile. `-Offline` forbids downloads during setup and Cargo builds. A fresh clone needs an initial online setup and Cargo build to populate both caches.

## Languages

| Language | Example | Compiler or runtime |
| --- | --- | --- |
| Rust | [addon.rs](../game/wasm/addons/rust/addon.rs) | Rust 1.101.0 for `wasm32-unknown-unknown` |
| C | [addon.c](../game/wasm/addons/c/addon.c) | WASI SDK 29 Clang, C17 |
| C++ | [addon.cpp](../game/wasm/addons/cpp/addon.cpp) | WASI SDK 29 Clang++, C++23 |
| Zig | [addon.zig](../game/wasm/addons/zig/addon.zig) | Zig 0.17.1 for `wasm32-freestanding` |
| Odin | [addon.odin](../game/wasm/addons/odin/addon.odin) | Odin dev-2026-12a for `freestanding_wasm32` |
| C3 | [addon.c3](../game/wasm/addons/c3/addon.c3) | [C3](https://c3-lang.org/faq/) 0.8.7 for [`wasm32`](https://c3-lang.org/build-your-project/project-config/) |
| AssemblyScript | [addon.ts](../game/wasm/addons/assemblyscript/addon.ts) | [asc](https://www.assemblyscript.org/compiler.html) 0.28.21, static buffer |
| C# | [addon.cs](../game/wasm/addons/csharp/addon.cs) | .NET SDK 11.0.101, Mono WASI 11.0.1 |
| Luau | [addon.luau](../game/wasm/addons/luau/addon.luau) | Luau 0.751 compiler and matching VM |
| JavaScript | [addon.js](../game/wasm/addons/javascript/addon.js) | QuickJS 2026-06-04 |
| TypeScript | [addon.ts](../game/wasm/addons/typescript/addon.ts) | TypeScript 7.1.2 to JavaScript, then QuickJS |

The first seven produce standalone Wasm modules with no host imports. C# produces a managed bundle, Luau produces bytecode, and JavaScript and TypeScript supply script payloads. Each payload runs in its own Wasmtime store with the appropriate Wasm runtime. Node is a build tool. Only use Luau bytecode produced by the pinned compiler from trusted source for these local checks.

## Files and builds

- [Rust pins](../tools/windows/rust.psd1) and [package pins](../tools/windows/packages.psd1) track archive URLs and hashes in Git. Setup verifies cached or downloaded archives before extraction. Official portable compiler distributions live in `.data/tools/`. The Windows Cargo shims compile from [Rust source](../tools/windows/zig.rs).
- The [runtime builders](../tools/addons) compile QuickJS and the Luau VM from pinned upstream sources. The .NET builder compiles the adapter and links Microsoft's Mono WASI libraries with the managed framework. WRECKSHOP's [runtime adapters](../game/wasm/runtimes) and [movement examples](../game/wasm/addons) are adapted from EGP-Wasm.
- `.data/cache/downloads/` holds archives. Cargo and Zig use their own directories under `.data/cache/`. Intermediate addon builds go to `.data/build/addons/`.
- `.data/exports/addons/<id>/` contains the module or payload. Shared runtime modules live in `.data/exports/addons/runtimes/`. The worker runs each selected example separately. `.data/validation/addons/<id>.json` identifies the last passing module and payload by SHA-256.

## Worker boundary

The [ABI v2 header](../game/wasm/abi/abi.h) defines 48-byte little-endian requests and replies. `egp_buffer()` returns a nonzero offset to 64 private bytes. `egp_exchange(48)` returns 48 after writing a reply in place, or zero on rejection. The worker checks every reply field, missing grants, invalid arguments and a valid exchange after rejection. The C# check also verifies the managed tick counter, GC proof and feature mask.

By default, the worker validates binary Wasm on stdin up to 64 MiB without executing it. The explicit `--check-addon` mode is a local test harness for the included examples. It limits fuel and memory, supplies only the [profile's imports](../game/worker/src/check/wasi.rs) and gives the guest no filesystem or network access. The live Bevy host, addon distribution and server permission policy remain separate integration work.
