# WRECKSHOP creator SDK

The [Wasm gameplay boundary](../markdowns/plan/core.md#wasm-gameplay-boundary)
defines how the SDK will expose reusable [core game](../game) operations.
All experience, mode and addon logic, including Sandbox and other first-party
gameplay, runs as Wasm guests through one versioned public C ABI. Only the
native Rust platform loader connects gameplay to Bevy and its libraries.
The [planned C ABI and language bindings](../markdowns/plan/abi.md) show
how typed calls will hide the exchange format.

Start with the [language guide](languages/README.md) to find a movement
addon and see how it runs. After [Windows setup](../markdowns/wasm.md), run
one fixture from the repository root.

```powershell
.\tools\xmake.ps1 check-addon movement-rust
```

The check builds the package and exercises one movement exchange protocol
in the Wasmtime worker. The [Rust package](../addons/rust/movement/addon.toml)
points both realm profiles at the same source. The [movement experience](../experiences/movement/experience.toml)
selects the package by ID. Neither step runs gameplay in a live session.

| Path | What creators can use today |
| --- | --- |
| [abi/abi.h](abi/abi.h) | ABI v2 request and reply layouts, capability bits and the current `egp_` exports |
| [languages/](languages/README.md) | Example index and reusable C# tick types and bridge |
| [runtimes/](runtimes/) | Adapter sources for Mono WASI, Luau and QuickJS used by the [builders](../tools/addons/) |
| [shaders/](shaders/README.md) | WESL placement guidance and planned host support |

Keep addon code in its package under `addons/<language>/<type>/`. The
[tooling catalog](../tools/addons/catalog.psd1) maps language IDs to build
profiles. Downloaded compilers and generated modules stay under `.data/`.

## When a gameplay operation is missing

Describe the reusable behavior and its expected result. Follow the
[integration plan](../markdowns/plan/bindings.md) from library bindings to
one Rust module that owns the implementation. Keep each feature independently
removable. Prove the operation through Bevy using an existing plugin or a
thin adapter, then expose it through the public Wasm C ABI. Pure tool-only
functions can use the Rust module directly without a Bevy plugin.
The movement ABI keeps its version 2 record layout and behavior. Its exports
change from `egp_` to `wreck_` in [one planned step](../markdowns/plan/abi.md#symbol-names).
