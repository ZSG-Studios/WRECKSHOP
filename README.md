# WRECKSHOP

A multiplayer sandbox where communities combine game modes and addons. See the [game and addon design](docs/design.md).

| Folder | Contents |
| --- | --- |
| [game/host](game/host) | WRECKSHOP client and server plugins, Bevy UI and Vulkan rendering |
| [game/worker](game/worker) | Separate Wasmtime process for addon validation |
| [engine/bevy](engine/bevy) | Full Bevy source, including [its engine crates](engine/bevy/crates) |
| [engine/rapier](engine/rapier) | 2D and 3D physics with both Bevy bindings |
| [engine/lightyear](engine/lightyear) and [engine/bevy_replicon](engine/bevy_replicon) | Lightyear networking and its Replicon synchronization layer |
| [libraries/wasmtime](libraries/wasmtime) | Wasmtime and Cranelift source |
| [tools](tools) and [docs](docs) | Build scripts, [upstream updates](docs/upstreams.md) and design notes |
| `.data/` | Ignored build files, caches, tools, exports, logs, temporary files, tests and validation output |

The root [Cargo workspace](Cargo.toml) owns two packages. All game code lives in `game/`. Each upstream project retains its own source layout and licenses. A normal Git clone includes all five source trees.

## Build on Windows

Use PowerShell from this folder. For a fresh clone, point setup at an unpacked Windows x64 Zig distribution. The tested toolchain is Rust 1.101.0 with Zig 0.17.1. Setup verifies and installs Rust under `.data/tools`. It leaves the system PATH unchanged.

```powershell
.\tools\windows\setup.ps1 -Zig 'C:\path\to\zig.exe'
.\tools\cargo.ps1 build --locked --workspace
.\tools\cargo.ps1 test --locked --workspace
.\tools\cargo.ps1 run --locked -p wreckshop
```

Run setup once per checkout. If Zig is on PATH, omit `-Zig`. The launcher also accepts a compatible Cargo installation on PATH when the portable toolchain is absent. Keep `Cargo.lock` in Git to pin the remaining dependencies.

The host selects Vulkan through Bevy's renderer. It registers Rapier 2D and 3D and Lightyear's client and server plugins. No connection opens on startup. The worker accepts one binary Wasm module on standard input, up to 64 MiB, and checks its format without executing guest code. Gameplay, the guest ABI and addon permissions are design work in [docs/design.md](docs/design.md).
