# WRECKSHOP

A multiplayer sandbox where communities combine game modes and addons. See the [game and addon design](docs/design.md).

| Folder | Contents |
| --- | --- |
| [game/host](game/host) | WRECKSHOP client and server plugins, Bevy UI and Vulkan rendering |
| [game/worker](game/worker) | Wasmtime worker for binary validation and explicit addon checks |
| [game/wasm](game/wasm) | Shared ABI, runtime adapters and [eleven addon examples](docs/wasm.md) |
| [engine/bevy](engine/bevy) | Full Bevy source, including [its engine crates](engine/bevy/crates) |
| [engine/rapier](engine/rapier) | 2D and 3D physics with both Bevy bindings |
| [engine/lightyear](engine/lightyear) and [engine/bevy_replicon](engine/bevy_replicon) | Lightyear networking and its Replicon synchronization layer |
| [libraries/wasmtime](libraries/wasmtime) | Wasmtime and Cranelift source |
| [tools](tools) and [docs](docs) | Build scripts, [upstream updates](docs/upstreams.md) and design notes |
| `.data/` | Ignored build files, caches, tools, exports, logs, temporary files, tests and validation output |

The root [Cargo workspace](Cargo.toml) owns two packages. All game code lives in `game/`. Each upstream project retains its own source layout and licenses. A normal Git clone includes all five source trees.

## Windows x64

Run [WRECKSHOP tooling](tools/wreckshop.ps1) in PowerShell 7.2 or later. Setup uses Windows `curl.exe` and `tar.exe` to install the pinned compilers and SDKs under `.data/tools/`. It leaves the system PATH unchanged.

```powershell
.\tools\wreckshop.ps1 setup
.\tools\wreckshop.ps1 doctor
.\tools\wreckshop.ps1 build
.\tools\wreckshop.ps1 test
.\tools\wreckshop.ps1 check
```

`build` and `test` use the locked Rust workspace. `check` builds the [addon examples](docs/wasm.md) and runs each in the worker. To check just C3, use `.\tools\wreckshop.ps1 check -Language C3`. Add `-Offline` once the required archives and Cargo dependencies are cached.

Use `.\tools\cargo.ps1 run --locked -p wreckshop` to launch the host. It selects Vulkan through Bevy, registers Rapier 2D and 3D and loads Lightyear's client and server plugins. Startup opens no network connection. Running addons inside a live game is still planned.
