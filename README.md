![WRECKSHOP concept art — a fan-powered kart clears a plywood ramp in a dockyard](markdowns/brand/yard.png)

# WRECKSHOP

**A multiplayer game platform in development with Rust and Bevy.** The native
platform handles rendering, physics and networking. Creators develop and
package gameplay separately as WebAssembly guests. An experience chooses
which addons each client and server needs. Sandbox, the first planned
construction game, will use the same public SDK as community projects.

**Current focus · two players, one shared object.** The
[movement experience](experiences/movement/README.md) selects a Rust addon. A
headless server runs the addon in a separate worker, and two graphical
clients take turns moving the same physics body.

**Windows checkpoint.** All 2,347 ordinary Windows x64 checks passed at
`48308d0c`. Final Windows checks affected by later changes, dedicated hardware
checks and [Stage 1 multiplayer acceptance](markdowns/plan/acceptance.md#stage-1-completion)
remain open.

[Windows setup](#windows-x64) · [Movement example](#try-the-movement-example) · [Named tests](#select-a-test) · [Addon languages](#supported-addon-languages) · [Platform](#how-the-pieces-fit) · [Roadmap](#project-board) · [Contribute](CONTRIBUTING.md)

## Supported addon languages

Each language has a [registered movement example](tools/tests/suites/native-guests/suite.json)
that can be checked independently in the worker. The
[Stage 0 Windows results](markdowns/plan/results/0B-REF.md) cover isolated
worker runs on the revisions listed there. The ordinary Windows checkpoint
above includes these guest checks. Live multiplayer across all nine remains
a Stage 3 milestone.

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
| **2 · Build together** | After SDK foundation | Build, wire and save a working gate with another player. Test undo, Blender import and the [editor viewport](markdowns/plan/editor.md#viewport-trial). |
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

Windows x64 is the first verification target. The [host backends](tools/pipeline/backends)
also include Linux x64 and Apple silicon macOS. Both await native qualification.
The [workspace task](xmake.lua) takes `xmake ws [options] command [subject]`.
[Lua](tools/pipeline/core/entry.lua) routes commands, JSON carries shared inputs
and Rust supplies native helpers. Blender automation uses Blender's Python.

Start in a full Git checkout with Git for Windows and an independently
verified Xmake 3.1.3 outside the directory setup will populate. Follow the
[host prerequisites and archive pins](tools/pipeline/domains/build/README.md#bootstrap).
For this shell only, set `XMAKE_GLOBALDIR` and `XMAKE_CONFIGDIR` to the
absolute paths of `.data/cache/xmake` and `.data/build/xmake` in the
checkout. Restore previous values when finished. The [previous bootstrap
and test scripts](https://github.com/ZSG-Studios/WRECKSHOP/tree/305459cd8e103b65a2d7c4fe1e402a0e373acfe4/tools)
remain in Git for comparison and rollback.

To explore the checkout before installing Cargo or a guest SDK, use
`xmake ws list` for addon languages and `xmake ws test-list` for registered
suites, case IDs and source files. Listing runs no cases.

With verified tool archives in `.data/cache/downloads/` and locked Cargo
registry and Git dependencies in `.data/cache/cargo/`, prepare the tools
from the checkout root.

```text
xmake ws --offline setup
xmake ws --offline doctor
```

For authorized downloads, use the [setup options](markdowns/skills/tooling.md#choose-the-smallest-relevant-command)
for tool archives and Cargo dependencies. Once `doctor` passes, run
`xmake ws --offline build` to compile the locked workspace. The
`xmake ws --offline test` command runs workspace tests and checks the
catalog. Follow the [test release rules](markdowns/team.md#repair-batch-rule)
before running tests. Registered suites have their own selectors below.

For isolated jobs follow the [slot lifecycle](markdowns/organization.md#validation-scope-and-recovery)
and [workspace helper requirements](tools/pipeline/domains/build/README.md#selected-workspace-build-and-test).

### Try the movement example

```text
xmake ws --offline catalog movement
xmake ws --offline test-case native-guests/rust-shared-abi-v2
```

The [expected catalog entry](tools/tests/suites/launch-startup/cases/catalog-movement.json)
names `movement-rust` for both client and server. The second command selects
one [Rust worker case](tools/tests/suites/native-guests/cases/rust-shared-abi-v2.json).
Follow the [walkthrough](documents/guides/check-an-addon.md) to inspect its
51 exchanges and the final run result. This check runs without a multiplayer session.

### Select a test

Use exact names from `xmake ws test-list`. Registered tests require
`--offline`, a matching host and target, and the [suite's inputs](tools/tests/suites/README.md#inputs-and-target).

| Scope | Example |
| --- | --- |
| One case that checks rejection of a duplicate entry | `xmake ws --offline test-case discovery/duplicate-qualification-row` |
| A complete suite | `xmake ws --offline test-suite layout` |
| Two suites in order | `xmake ws --offline test-batch layout,discovery` |

Open the directory printed as `Verification records` under
`.data/validation/verification/`. Its `result.json` records the verdict for
the requested scope. A passing case leaves the rest of its suite unverified.
See the [testing guide](markdowns/testing.md) for case selection and evidence.

<details>
<summary>More developer commands</summary>

| Task | Command |
| --- | --- |
| Build the client or headless server | `xmake ws --offline build-client` or `xmake ws --offline build-server` |
| Launch the local application | `xmake ws --offline run` |
| List catalog entries | `xmake ws --offline catalog` |
| Check all movement examples | `xmake ws --offline check` |
| Build and check one addon by package ID | `xmake ws --offline check-addon movement-rust` |
| Prepare the C# worker and packer | `xmake ws --offline prepare-csharp` |
| Check the C# addon | `xmake ws --offline check-addon movement-csharp` |
| Label a run and limit completed history | `xmake ws --offline --label=physics-fix --keep=5 check-addon movement-rust` |

A smaller retention limit can remove older results immediately. Read the
[run history rules](markdowns/organization.md#run-history) before changing it.

</details>

## Find your way around

- **Platform** — [Startup](game/main.rs), [client](game/client), [server](game/server), [shared systems](game/shared) and [runtime](game/runtime).
- **Creators** — [Addon examples](addons), [experiences](experiences), [SDK](sdk), [guides](documents/guides/) and [visual direction](markdowns/brand/README.md).
- **Development** — [Engine sources](engine), [upstream versions](markdowns/upstreams.md), [build tasks](xmake.lua), [documentation site](website/README.md) and [project layout](markdowns/organization.md).

## Licenses

The game and editor use PolyForm Shield 1.0.0. The SDK, examples and tools
are available under MIT or Apache 2.0. See [licenses and permission requests](LICENSE.md)
and [third-party notices](THIRD-PARTY-NOTICES.md).
