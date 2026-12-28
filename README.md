# WRECKSHOP

WRECKSHOP is a multiplayer game platform. The core in [game/](game)
provides the tools and services that power addons. **Sandbox** is a planned,
independent [experience](experiences/README.md) built with the same public
SDK available to every creator. See [how the two fit together](markdowns/design.md#core-game-and-sandbox).

In the [planned architecture](markdowns/plan/core.md#wasm-gameplay-boundary),
only the native Rust platform loader connects gameplay to Bevy and its
libraries. All executable logic for experiences, game modes and addons runs
in Wasm guests. Sandbox and every first-party project use the same versioned
public C ABI as community projects in editor play, clients and servers.
Only data, assets and WESL ship outside Wasm as non-gameplay content.

Read the [engine and platform plan](markdowns/plan/README.md) for milestones and
release targets. The [source audit](markdowns/plan/audit.md) distinguishes
current features from work still needed, and the
[recorded decisions](markdowns/plan/decisions.md) settle product choices. See the [project layout](markdowns/organization.md)
for source ownership, language-first addon runs and native engine checks.

The plan selects [DuckDB](markdowns/plan/packages.md#one-database-engine)
for all local and hosted database workloads. For [navigation](markdowns/plan/runtime.md#character-navigation),
Landmass handles agents and routes, Rerecast generates 3D walkable surfaces
and 2D levels supply their own mesh input. Rapier resolves movement.
These integrations still need implementation and testing.

| Folder | Contents |
| --- | --- |
| [game/main.rs](game/main.rs) | Platform startup and offline catalog commands |
| [game/client](game/client) | Bevy rendering and client networking. Interface, input, camera and audio are planned. |
| [game/shared](game/shared) | Addon, experience and game mode definitions, TOML parsing, networking and physics |
| [game/server](game/server) | Server plugin registration in `sessions/`. Authoritative simulation, permissions and persistence are planned. |
| [game/runtime](game/runtime) | [Catalog selection](game/runtime/addon-host), [Wasmtime worker](game/runtime/addon-worker) for validation and explicit addon checks, and [movement ABI bindings](game/runtime/bindings) |
| [sdk](sdk/README.md) | Shared ABI, [language guide](sdk/languages/README.md) and runtime adapters. Shader support is planned. |
| [addons](addons) | Nine independent [movement addons](markdowns/wasm.md) grouped by language and type |
| [experiences](experiences) | Game modes, addon selections and realm profiles |
| [editor](editor/README.md) | Planned standalone Rust editor with GPUI Community Edition and a Bevy viewport |
| [engine/bevy](engine/bevy) | Full Bevy source, including [its engine crates](engine/bevy/crates) |
| [engine/rapier](engine/rapier) | 2D and 3D physics with both Bevy bindings |
| [engine/lightyear](engine/lightyear) and [engine/bevy_replicon](engine/bevy_replicon) | Lightyear networking and its Replicon synchronization layer |
| [engine/bevy_steamworks](engine/bevy_steamworks) | [Optional desktop Steam integration](markdowns/upstreams.md#steamworks-compatibility) for initialization and callbacks. Local play works independently. |
| [engine/wasmtime](engine/wasmtime) | Wasmtime and Cranelift source |
| [xmake.lua](xmake.lua) and [tools](tools) | Workspace tasks, PowerShell launcher, run records and portable compilers |
| [markdowns](markdowns) | Internal [plan](markdowns/plan/README.md), design, procedures and [upstream updates](markdowns/upstreams.md) |
| [documents](documents/README.md) and [website](website/README.md) | Public Markdown guides and the Astro and Starlight site |
| `.data/` | Ignored build files, caches, tools, exports, logs, temporary files, tests and validation output |
| `old/` | Ignored local references, independent of the build and safe to omit from a clone |

The root [Cargo workspace](Cargo.toml) owns the platform and worker. Addons and experiences live alongside the platform so their source can evolve independently. Each upstream retains its own source layout and licenses. A normal Git clone includes all six source trees.

Launch targets Windows and Linux with Vulkan for the client and editor
and a headless dedicated server on each. Required follow-ups include all
three products on Apple silicon macOS with Metal for graphics, plus Android
and iOS game clients with [full desktop addon parity](markdowns/plan/acceptance.md#mobile-client-parity).
No follow-up dates are set.

Current tests start on Windows, the only hardware GPU test platform in
this phase. Linux CPU and headless checks follow immediately. Graphics on
Linux and all later targets remain unverified until separately exercised.

The first playable [session](markdowns/plan/runtime.md#first-playable-session)
will use one host, two clients and the Rust movement addon compiled to Wasm.
Movement ABI v2 keeps its record layout and behavior. Its exports use the
[`wreck_` prefix](markdowns/plan/abi.md#symbol-names). The [module ownership rules](markdowns/plan/bindings.md#module-ownership)
explain how reusable platform features reach the public SDK.

## Windows x64

Run the [portable Xmake launcher](tools/xmake.ps1) from the checkout root
with PowerShell 7.2 or later and Git for Windows on `PATH`. Without Git, setup
and builds stop with `Git is not on Path. Install Git for Windows.` The launcher provisions Xmake 3.1.3, keeps its local
paths under `.data/` and calls the [workspace task](xmake.lua). Cargo
manages Rust dependencies and compilation.

```powershell
.\tools\xmake.ps1 list
.\tools\xmake.ps1 setup
.\tools\xmake.ps1 doctor
.\tools\xmake.ps1 layout
.\tools\xmake.ps1 build
.\tools\xmake.ps1 test
.\tools\xmake.ps1 --label movement check-addon movement-rust
```

Use the same launcher for the website, run-history tests and upstream comparisons. Setup installs portable tools under `.data/tools/` and leaves the system PATH unchanged.

`build` and `test` use the locked Rust workspace. `check` builds the [addon examples](markdowns/wasm.md) and runs each in the worker. To check just C3, use `.\tools\xmake.ps1 --language=c3 check`. Add `--offline` once the required archives and Cargo dependencies are cached.

After setup, run `.\tools\xmake.ps1 prepare-csharp` to build the
`wreckshop-worker` executable and the Rust `wreckshop-dotnet-pack` packer
in separate locked Cargo builds. Add `--offline` before `prepare-csharp`
when the dependencies are cached. This command verifies host-tool build
readiness only. To build and validate the C# movement guest,
run `.\tools\xmake.ps1 check-addon movement-csharp`.

## Label runs and limit local history

```powershell
.\tools\xmake.ps1 --label=platform-baseline build
.\tools\xmake.ps1 --label=realm-selection test
.\tools\xmake.ps1 --label=physics-fix --keep=5 check-addon movement-rust
```

The default is **five completed runs per subject**. A label adds a readable
suffix to the same run folder across logs, temporary tests and validation.
Use `--keep` to change the limit for that invocation. A smaller limit
can remove older run history immediately. See [history rules](markdowns/organization.md#run-history).

## Inspect the platform catalog

The platform embeds the checked-in definitions at compile time. List the
available IDs or inspect one selection without opening a window or connecting
to a server.

```powershell
.\tools\xmake.ps1 catalog
.\tools\xmake.ps1 catalog movement
.\tools\xmake.ps1 catalog movement-rust
```

The [movement experience](experiences/movement/experience.toml) selects the Rust
addon for both realms. Client and server profiles can select different subsets
of the experience's declared addons. Catalog inspection reads definitions.
Live guest execution, package distribution and multiplayer sessions remain
separate integration work.

Use `.\tools\xmake.ps1 run` to launch the host. It selects Vulkan through Bevy, registers Rapier 2D and 3D and loads Lightyear's client and server plugins. Startup opens no network connection. Running addons inside a live game is still planned.

## Licenses

The SDK, addons, experiences and tools are open source under MIT or Apache 2.0.
The game and editor are source available under PolyForm Shield 1.0.0. You can
read, change and improve them, but not repackage them as a competing product.
See [LICENSE.md](LICENSE.md), the [third-party notices](THIRD-PARTY-NOTICES.md)
and [how to contribute](CONTRIBUTING.md).
