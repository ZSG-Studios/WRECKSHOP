![WRECKSHOP concept art — a fan-powered kart clears a plywood ramp in a dockyard](markdowns/brand/yard.png)

# WRECKSHOP

WRECKSHOP is a multiplayer game platform built with Rust and Bevy. Creators combine
small, reusable addons into games. **Sandbox** is the first planned construction
game. It will use the same public tools as community projects.

Imagine building a gate with a friend. One addon places the hinge, another
detects a vehicle, and a third sounds an alarm. Remove the alarm and the gate
should still open. That's the design goal for [building together](markdowns/design.md).

[Try the movement addon](documents/guides/check-an-addon.md) · [Project board](#project-board) · [Build on Windows](#windows-x64) · [Contribute](CONTRIBUTING.md)

## Project board

| Status | Milestone | What it covers |
| --- | --- | --- |
| **Done** | Stage 0 · Foundation | [Start and exit a blank experience](markdowns/plan/results/CORE-00.md) without Sandbox. [Run movement in an isolated worker](markdowns/plan/results/0B-REF.md) on Windows. |
| **In progress** | Stage 1 · First playable | [Two players, one server](markdowns/plan/acceptance.md#first-playable-decision). Verify who controls the same object, what each player sees after reconnecting, and how movement recovers if the worker stops. |
| **Next** | Stage 2 · Build together | [Test a construction tool, sensor and alarm](markdowns/plan/delivery.md#first-run-and-parallel-work) across three languages. Check save, reopen and undo. [Test the Bevy viewport](markdowns/plan/editor.md#viewport-trial) inside the editor. |

[Full roadmap](markdowns/plan/README.md#delivery-order) · [Acceptance criteria](markdowns/plan/acceptance.md) · [Test results](markdowns/plan/results)

## How the pieces fit

| | Component | What it does |
| --- | --- | --- |
| <img src="markdowns/brand/experience.svg" width="32" alt=""> | [Experience](experiences/README.md) | Selects a game mode and the addons each client and server needs. Compare [blank](experiences/blank/experience.toml) with [movement](experiences/movement/experience.toml). |
| <img src="markdowns/brand/addon.svg" width="32" alt=""> | [Addon](addons/rust/movement) | Implements a behavior such as movement. The examples cover [nine languages](sdk/languages/README.md). |
| <img src="markdowns/brand/sdk.svg" width="32" alt=""> | [SDK](sdk/README.md) | Gives addons a shared way to read state and request changes through language bindings. |
| <img src="markdowns/brand/w.svg" width="32" alt=""> | [Platform](game) | Loads the selected packages. Native Rust connects to Bevy, Rapier physics and Lightyear networking. A separate [Wasmtime worker](game/runtime/addon-worker) runs WebAssembly code. |

The [planned editor](editor/README.md) will let creators build scenes and play
them through the same loader as the game. Experience, addon and editor extension
code [runs behind the public Wasm interface](markdowns/plan/core.md#wasm-gameplay-boundary).

## Windows x64

Start with a full Git clone, PowerShell 7.2 or newer, and Git for Windows.
Make sure `git`, `curl.exe` and `tar.exe` are on your PATH. Run these commands
online from the checkout root the first time.

```powershell
.\tools\xmake.ps1 setup
.\tools\xmake.ps1 doctor
.\tools\xmake.ps1 build
.\tools\xmake.ps1 test
```

The [Xmake launcher](tools/xmake.ps1) keeps portable tools and build output
under `.data/`. Cargo builds the locked Rust workspace. Once dependencies
are cached, add `--offline` before the task name.

### Try the movement example

```powershell
.\tools\xmake.ps1 catalog movement
.\tools\xmake.ps1 check-addon movement-rust
```

The first command shows which packages the experience selects. The second
runs the Rust addon in isolation. See the [walkthrough](documents/guides/check-an-addon.md)
for expected output. The [live session](experiences/movement/README.md)
also needs a server and two clients.

<details>
<summary>More developer commands</summary>

| Task | Command |
| --- | --- |
| List workspace tasks | `.\tools\xmake.ps1 list` |
| Check the repository layout | `.\tools\xmake.ps1 layout` |
| Launch the local application | `.\tools\xmake.ps1 run` |
| List catalog entries | `.\tools\xmake.ps1 catalog` |
| Check all movement examples | `.\tools\xmake.ps1 check` |
| Prepare the C# worker and packer | `.\tools\xmake.ps1 prepare-csharp` |
| Check the C# addon | `.\tools\xmake.ps1 check-addon movement-csharp` |
| Label a run and limit completed history | `.\tools\xmake.ps1 --label=physics-fix --keep=5 check-addon movement-rust` |

A smaller retention limit can remove older results immediately. Read the
[run history rules](markdowns/organization.md#run-history) before changing it.

</details>

## Find your way around

- **Platform** — [Startup](game/main.rs), [client](game/client), [server](game/server), [shared systems](game/shared) and [runtime](game/runtime).
- **Creators** — [Addon examples](addons), [experiences](experiences), [SDK](sdk), [guides](documents/README.md) and [visual direction](markdowns/brand/README.md).
- **Development** — [Engine sources](engine), [upstream versions](markdowns/upstreams.md), [build tasks](xmake.lua), [documentation site](website/README.md) and [project layout](markdowns/organization.md).

## Licenses

The game and editor use PolyForm Shield 1.0.0. The SDK, examples and tools
are available under MIT or Apache 2.0. See [licenses and permission requests](LICENSE.md)
and [third-party notices](THIRD-PARTY-NOTICES.md).
