# Addon languages

Each ID below selects an independent ABI v2 movement example. From the
checkout root, use `./tools/xmake.ps1 --language=rust check` to select by
language ID, or `./tools/xmake.ps1 check-addon movement-rust` to select by
package ID. See the [launcher guide](../../markdowns/wasm.md) for setup and
compiler versions.

| Language ID | Package | How the worker runs it |
| --- | --- | --- |
| `rust` | [Rust](../../addons/rust/movement/) | Standalone Wasm with a Rust bridge |
| `c` | [C](../../addons/c/movement/) | Standalone Wasm with a C bridge using the ABI header |
| `cpp` | [C++](../../addons/cpp/movement/) | Standalone Wasm with a C++ bridge using the ABI header |
| `zig` | [Zig](../../addons/zig/movement/) | Standalone Wasm with a Zig bridge |
| `odin` | [Odin](../../addons/odin/movement/) | Standalone Wasm with ABI exports in the example |
| `c3` | [C3](../../addons/c3/movement/) | Standalone Wasm with ABI exports in the example |
| `assemblyscript` | [AssemblyScript](../../addons/assemblyscript/movement/) | Standalone Wasm with a static exchange buffer |
| `csharp` | [C#](../../addons/csharp/movement/) | Managed bundle with the [Mono WASI adapter](../runtimes/dotnet/reactor.c) |
| `luau` | [Luau](../../addons/luau/movement/) | Compiled bytecode with the [Luau VM adapter](../runtimes/luau/adapter.cpp) |
| `javascript` | [JavaScript](../../addons/javascript/movement/) | JavaScript source with the [QuickJS adapter](../runtimes/quickjs/adapter.c) |
| `typescript` | [TypeScript](../../addons/typescript/movement/) | JavaScript emitted by TypeScript with the same QuickJS adapter |

## Reusable source

The [ABI header](../abi/abi.h) defines the shared wire format. The seven
standalone examples implement the exchange in their own packages. The
other four pair an addon payload with a runtime compiled to Wasm. JavaScript
and TypeScript reuse the same runtime module in separate worker stores.

C# currently has its own SDK source here. The [SDK project](csharp/Egp.Managed.Sdk.csproj)
compiles [Tick.cs](csharp/Tick.cs) for the request and reply types. The
[addon project](../../addons/csharp/movement/shared/src/Egp.Addon.csproj)
references that project and links [Bridge.cs](csharp/Bridge.cs) into the
addon assembly. The Mono WASI adapter lives separately under `sdk/runtimes/`.
For the other languages, start with the linked packages and their local
source. There are no separate SDK projects for them.

The `egp_` exports and `Egp.*` names are current. They become `wreck_` and
`Wreck.*` in [one planned change](../../markdowns/plan/abi.md#symbol-names).
