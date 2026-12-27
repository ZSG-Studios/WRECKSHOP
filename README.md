# WRECKSHOP

WRECKSHOP is a multiplayer game platform. The core in [game/](game)
provides the tools and services that power addons. **Sandbox** is a planned,
independent [experience](experiences/README.md) built with the same public
SDK available to every creator. See [how the two fit together](docs/design.md#core-game-and-sandbox).

Read the [engine and platform plan](docs/plan/README.md) for milestones and
release targets. The [source audit](docs/plan/audit.md) distinguishes current
features from work still needed. See the [project layout](docs/organization.md)
for source ownership, language-first addon runs and native engine checks.

| Folder | Contents |
| --- | --- |
| [game/main.rs](game/main.rs) | Platform startup and offline catalog commands |
| [game/client](game/client) | Bevy rendering and client networking. Interface, input, camera and audio are planned. |
| [game/shared](game/shared) | Addon, experience and game mode definitions, TOML parsing, networking and physics |
| [game/server](game/server) | Server plugin registration in `sessions/`. Authoritative simulation, permissions and persistence are planned. |
| [game/runtime](game/runtime) | [Catalog selection](game/runtime/addon-host), [Wasmtime worker](game/runtime/addon-worker) for validation and explicit addon checks, and [movement ABI bindings](game/runtime/bindings) |
| [sdk](sdk/README.md) | Shared ABI, [language guide](sdk/languages/README.md) and runtime adapters. Shader support is planned. |
| [addons](addons) | Eleven independent [movement addons](docs/wasm.md) grouped by language and type |
| [experiences](experiences) | Game modes, addon selections and realm profiles |
| [editor](editor/README.md) | Planned standalone Rust editor with GPUI Community Edition and a Bevy viewport |
| [engine/bevy](engine/bevy) | Full Bevy source, including [its engine crates](engine/bevy/crates) |
| [engine/rapier](engine/rapier) | 2D and 3D physics with both Bevy bindings |
| [engine/lightyear](engine/lightyear) and [engine/bevy_replicon](engine/bevy_replicon) | Lightyear networking and its Replicon synchronization layer |
| [engine/wasmtime](engine/wasmtime) | Wasmtime and Cranelift source |
| [xmake.lua](xmake.lua) and [tools](tools) | Workspace tasks, PowerShell launcher, run records and portable compilers |
| [docs](docs) | Internal [plan](docs/plan/README.md), design, procedures and [upstream updates](docs/upstreams.md) |
| [documents](documents/README.md) and [website](website/README.md) | Public Markdown guides and the Astro and Starlight site |
| `.data/` | Ignored build files, caches, tools, exports, logs, temporary files, tests and validation output |
| `old/` | Ignored local references, independent of the build and safe to omit from a clone |

The root [Cargo workspace](Cargo.toml) owns the platform and worker. Addons and experiences live alongside the platform so their source can evolve independently. Each upstream retains its own source layout and licenses. A normal Git clone includes all five source trees.

The client and editor target Windows and Linux with Vulkan and macOS with
Metal through Bevy/wgpu. Dedicated servers target Windows and Linux.
The first playable [session](docs/plan/runtime.md#first-playable-session)
will use one host, two clients and the Rust movement addon.

## Windows x64

Run the [portable Xmake launcher](tools/xmake.ps1) from the checkout root
with PowerShell 7.2 or later. It provisions Xmake 3.1.3, keeps its local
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

The underlying PowerShell commands also work directly. Setup uses Windows
`curl.exe` and `tar.exe` to install pinned compilers and SDKs under
`.data/tools/`. It leaves the system PATH unchanged.

```powershell
.\tools\wreckshop.ps1 setup
.\tools\wreckshop.ps1 doctor
.\tools\wreckshop.ps1 build
.\tools\wreckshop.ps1 test
.\tools\wreckshop.ps1 check-addon movement-rust
.\tools\wreckshop.ps1 check
```

`build` and `test` use the locked Rust workspace. `check` builds the [addon examples](docs/wasm.md) and runs each in the worker. To check just C3, use `.\tools\wreckshop.ps1 check -Language C3`. Add `-Offline` once the required archives and Cargo dependencies are cached.

## Label runs and limit local history

```powershell
.\tools\wreckshop.ps1 build -RunLabel platform-baseline
.\tools\wreckshop.ps1 test -RunLabel realm-selection
.\tools\wreckshop.ps1 check-addon movement-rust -RunLabel physics-fix -KeepRuns 5
```

The default is **five completed runs per subject**. A label adds a readable
suffix to the same run folder across logs, temporary tests and validation.
Use `-KeepRuns` to change the limit for that invocation. A smaller limit
can remove older run history immediately. See [history rules](docs/organization.md#run-history).

## Inspect the platform catalog

The platform embeds the checked-in definitions at compile time. List the
available IDs or inspect one selection without opening a window or connecting
to a server.

```powershell
.\tools\cargo.ps1 run --locked -p wreckshop -- --catalog
.\tools\cargo.ps1 run --locked -p wreckshop -- --catalog movement
.\tools\cargo.ps1 run --locked -p wreckshop -- --catalog movement-rust
```

The [movement experience](experiences/movement/experience.toml) selects the Rust
addon for both realms. Client and server profiles can select different subsets
of the experience's declared addons. Catalog inspection reads definitions.
Live guest execution, package distribution and multiplayer sessions remain
separate integration work.

Use `.\tools\cargo.ps1 run --locked -p wreckshop` to launch the host. It selects Vulkan through Bevy, registers Rapier 2D and 3D and loads Lightyear's client and server plugins. Startup opens no network connection. Running addons inside a live game is still planned.
