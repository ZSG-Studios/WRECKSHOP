![WRECKSHOP concept art — a fan-powered kart clears a plywood ramp in a dockyard](markdowns/brand/yard.png)

# WRECKSHOP

**A multiplayer game platform built with Rust and Bevy.** Creators assemble
games from reusable WebAssembly addons. Sandbox, the first planned construction
game, will use the same public SDK as community projects.

[Supported languages](#supported-addon-languages) · [Project board](#project-board) · [Editor](#the-wreckshop-editor) · [Platform](#building-games-on-wreckshop) · [Windows setup](#windows-x64) · [Creator guide](documents/guides/check-an-addon.md) · [Contribute](CONTRIBUTING.md)

## Supported addon languages

All nine languages have a runnable movement example for the isolated worker.
The [first multiplayer session](experiences/movement/README.md) uses Rust.
Live multiplayer support across all nine is a Stage 3 milestone.

| Execution in the worker | Movement examples |
| :--- | :--- |
| Compiled directly to WebAssembly | [Rust](addons/rust/movement) · [C](addons/c/movement) · [C++](addons/cpp/movement) · [Zig](addons/zig/movement) · [Odin](addons/odin/movement) · [C3](addons/c3/movement) · [AssemblyScript](addons/assemblyscript/movement) |
| Managed code with Mono in WebAssembly | [C#](addons/csharp/movement) |
| Bytecode with the Luau VM in WebAssembly | [Luau](addons/luau/movement) |

[Language IDs and bindings](sdk/languages/README.md) · [Compilers and runtimes](markdowns/wasm.md)

## Project board

After Stage 1, the [SDK foundation checkpoint](markdowns/plan/sdk-tests.md#sdk-foundation)
will test whether a creator can change a movement rule, run it and fix a mistake
in each of the nine languages. Stage 2 feature work follows that checkpoint.

| Stage | Status | Milestone |
| :--- | :--- | :--- |
| **0 · Foundation** | Done | [Start a blank experience](markdowns/plan/results/CORE-00.md) without Sandbox and [run movement](markdowns/plan/results/0B-REF.md) in an isolated worker on Windows. |
| **1 · First playable** | **In progress** | [Connect two players](markdowns/plan/acceptance.md#first-playable-decision) to one server. Verify shared control, collisions, late joins and recovery after disconnects. |
| **2 · Build together** | Next | Build, wire and save a working gate with another player. Test undo, Blender import and the [editor viewport](markdowns/plan/editor.md#viewport-trial). |
| **3 · Open the platform** | Planned | Run live addons in all nine languages. Reuse tools across games, switch experiences and share a map. |
| **4 · Operate worlds** | Planned | Test persistent saves, server discovery, moderation and voice. Recover from interrupted updates and host transfers. |
| **5 · Qualify launch** | Planned | Verify the packaged game, editor, server and SDK on Windows and Linux. Publish measured performance limits. |
| **6 · Designate 1.0** | Post-launch | Check older addons, projects and saved worlds against new releases. Publish compatibility and migration guides. |

[Full roadmap](markdowns/plan/README.md#delivery-order) · [Acceptance criteria](markdowns/plan/acceptance.md) · [Test results](markdowns/plan/results)

## How the pieces fit

A gate is a simple example of the planned [construction system](markdowns/design.md).
One addon places the hinge, another detects a vehicle, and a third sounds an
alarm. Removing the alarm should leave the gate and sensor working.

| | Component | What it does |
| --- | --- | --- |
| <img src="markdowns/brand/experience.svg" width="32" alt=""> | [Experience](experiences/README.md) | Selects a game mode and the addons each client and server needs. Compare [blank](experiences/blank/experience.toml) with [movement](experiences/movement/experience.toml). |
| <img src="markdowns/brand/addon.svg" width="32" alt=""> | [Addon](addons/rust/movement) | Implements a behavior such as movement. |
| <img src="markdowns/brand/sdk.svg" width="32" alt=""> | [SDK](sdk/README.md) | Gives addons a shared way to read state and request changes through language bindings. |
| <img src="markdowns/brand/w.svg" width="32" alt=""> | [Platform](game) | Loads the selected packages. Native Rust connects to Bevy, Rapier physics and Lightyear networking. A separate [Wasmtime worker](game/runtime/addon-worker) runs WebAssembly code. |

## The WRECKSHOP editor

**Planned · Stage 2 starts with the viewport.** The [standalone editor](editor/README.md)
will use Bevy for both the scene and the workspace. Dock a scene tree beside
the viewport, select an object and edit its properties in a Feathers panel.
The first trial will check that typing in a field leaves the camera still and
that the scene stays sharp and responsive as panels move.

| Workflow | What creators will be able to do |
| :--- | :--- |
| [Build a scene](markdowns/plan/editor.md#authoring-and-tools) | Arrange objects in 2D or 3D, edit properties, save reusable prefabs and undo changes. |
| [Bring in Blender assets](markdowns/plan/editor.md#first-import) | Preview a model, assign materials and colliders, then reimport a revised mesh without losing local overrides. |
| [Test multiplayer](markdowns/plan/editor.md#editor-modules) | Launch a local server and test clients through the game loader. Stop the session and return to the original scene. |
| [Profile a session](markdowns/plan/diagnostics.md#find-the-cause) | Trace a slow frame or server tick to the system or addon responsible. Compare captures before and after a fix. |
| [Extend the editor](markdowns/plan/editor.md#core-and-optional-tools) | Add panels, inspectors, gizmos and importers through Wasm. Players can use the finished content without installing the tools that made it. |

## Building games on WRECKSHOP

The platform is designed for complete games as well as individual addons.
These capabilities are on the [roadmap](markdowns/plan/README.md#delivery-order).

- **Create a game from scratch.** Start with a blank experience and define
  [controls, cameras, game rules and HUDs](markdowns/plan/creator-api.md#proving-a-complete-game).
  Sandbox uses the same public interface and stays optional.
- **Share features across languages.** Games and addons can publish
  [versioned APIs](markdowns/plan/contracts.md#share-a-contract). A Rust game
  could call a C# crafting addon while a Luau HUD displays inventory changes.
- **Build together.** The [server](markdowns/plan/runtime.md#first-playable-session)
  decides who controls a shared object. Players joining late or reconnecting
  should see its current position and owner.
- **Run and share worlds.** Choose [offline, LAN or hosted play](markdowns/plan/packages.md#hosting-and-community),
  with persistent saves, moderation and recovery after interrupted updates.
  [Local packages and Steam Workshop](markdowns/plan/packages.md#distribution)
  give creators separate ways to distribute work. Local play stays independent of Steam.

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
for expected output. The live session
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
