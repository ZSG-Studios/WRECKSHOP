# WRECKSHOP creator SDK

The [core game](../game) implements reusable tools and services. The SDK
exposes their public contracts to addons and experiences. The planned
[Sandbox experience](../markdowns/design.md#core-game-and-sandbox) uses these
same contracts with the same access checks as every other creator.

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
| [abi/abi.h](abi/abi.h) | ABI v2 request and reply layouts, capability bits and Wasm exports |
| [languages/](languages/README.md) | Example index and reusable C# tick types and bridge |
| [runtimes/](runtimes/) | Adapter sources for Mono WASI, Luau and QuickJS used by the [builders](../tools/addons/) |
| [shaders/](shaders/README.md) | WESL placement guidance and planned host support |

Keep addon code in its package under `addons/<language>/<type>/`. The
[tooling catalog](../tools/addons/catalog.psd1) maps language IDs to build
profiles. Downloaded compilers and generated modules stay under `.data/`.
