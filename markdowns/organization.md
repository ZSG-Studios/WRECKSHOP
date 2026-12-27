# WRECKSHOP organization plan

Use the same folder order for every build, test and validation run. Choose the
subject first, then the run. For addons, choose the language before the addon
type. For native Bevy as a whole, go to `engine/bevy/core`.

## Engine source layout

Use the same subject names across source, tools, tests, documentation and
generated runs. Preserve upstream folder names, SDK and Cargo conventions.

```text
engine/
  bevy/                 Native engine, ECS, UI and rendering
  rapier/               2D and 3D physics
  lightyear/            Networking
  bevy_replicon/        Replication
  bevy_steamworks/      Optional Steam client services
  wasmtime/             WebAssembly engine and Cranelift
game/
  Cargo.toml
  main.rs               Core platform startup and offline catalog commands
  client/
    rendering/          Bevy presentation, Vulkan today and Metal planned for macOS
    interface/          Reserved for game UI
    input/              Reserved for local controls
    camera/             Reserved for camera behavior
    audio/              Reserved for sound
  shared/
    addons/             Addon and module profile types
    experiences/        Experience and realm profile types
    gamemodes/          Game mode definitions
    networking/         Client and server plugin setup
    physics/            Rapier 2D and 3D registration
    schemas/            Shared TOML parsing
  server/
    simulation/         Reserved for authoritative simulation
    sessions/           Lightyear server plugin registration
    permissions/        Reserved for server permission policy
    persistence/        Reserved for saved state
  runtime/
    addon-host/         Offline catalog and realm selection
    addon-worker/       Wasmtime validation and explicit guest checks
    bindings/           Host types for the movement ABI
editor/                 Standalone native Rust editor, planned
  interface/            GPUI Community Edition window, panels and focus
  viewport/             Bevy render target, camera, picking and transform tools
  input/                Focus, mouse capture and routing to the active view
  scene/                Authored state, edit commands, undo and recovery
  assets/               Import recipes, previews and reimport workflows
  play/                 Isolated play sessions and test clients
sdk/
  abi/                  Shared guest ABI
  languages/            Language integration guides
  runtimes/             .NET, Luau and QuickJS adapters
  shaders/              Reserved for shader support
addons/<language>/<type>/
  addon.toml
  client/profile.toml
  shared/src/
  server/profile.toml
  tests/validation.toml
experiences/<id>/
  experience.toml       Game mode and selected addon IDs
  client/profile.toml
  shared/profile.toml
  server/profile.toml
xmake.lua               Workspace task entry point
tools/                  Shared launchers and subject-specific builders
markdowns/              Internal design, organization, setup and procedures
  plan/                 Platform roadmap, source audit and acceptance criteria
documents/              Public Markdown pages and task guides
website/                Astro and Starlight website sources
.data/                  Disposable local state
old/                    Ignored reference projects, independent of the workspace
```

Start at [game/main.rs](../game/main.rs) to trace startup. The catalog reads
embedded definitions. Registering the networking plugins opens no connection.
Only the worker runs the explicit addon checks. Live guest execution and
multiplayer sessions remain planned. Reserved paths mark future responsibilities.

The [editor](../editor/README.md) is a sibling of `game/` and `experiences/`.
The modules above are planned responsibilities. Create them as features land.
Use [editor subjects](plan/editor.md#editor-modules) for tooling and tests.
Keep GPUI desktop state out of game packages and share the same import,
schema and package contracts with the CLI. Apply client, shared and server
boundaries to the experience being edited and to its test sessions.

**Core and Sandbox.** Build reusable tool operations in `game/` and expose
them through `sdk/`. Keep selection, previews and input in `game/client/`,
shared contracts in `game/shared/` and authoritative changes in `game/server/`.
The planned `experiences/sandbox/` owns its experience manifest, client,
shared and server profiles, maps, defaults and tests. Keep reusable tool
addons in `addons/<language>/<type>/` and select them by ID. A Sandbox
composition test belongs under `experiences/sandbox/<suite>`. Give the core
operation and each addon their own independent tests. See the
[ownership examples](design.md#core-game-and-sandbox).

See the [SDK overview](../sdk/README.md) and [language guide](../sdk/languages/README.md)
for addon development. Keep the platform independent of any particular mode.
Choose a language from
the [compiler catalog](../tools/addons/catalog.psd1), then a stable lowercase
type such as `movement`. Use kebab-case for multiword package IDs. The CLI
continues to accept `movement-rust` for [addons/rust/movement](../addons/rust/movement).
One implementation can serve both realms. Add realm-specific source only
when behavior differs. Keep maps and composition tests with the experience.
Use the same subject folders for specialized tooling and tests. Shared
launchers, project guides and upstream trees keep their natural structure.

See [package boundaries](design.md#package-layout), [upstream management](upstreams.md)
and the [launcher output reference](wasm.md#current-launcher-outputs).
Recognize earlier timestamped receipts without renaming their folders. Apply [retention](#run-history) to recognized runs.

## Finding a run

For a Rust movement check, open the timestamp folder to read the individual
logs directly. A second run creates a sibling folder.

```text
.data/logs/
  addons/
    rust/
      movement/
        2026-12-27_14-02-31/
          build.log
          test.log
          validation.log
        2026-12-27_14-10-09/
          build.log
          test.log
          validation.log
      inventory/                         future addon type
    csharp/
      movement/
        2026-12-27_14-02-31/
          build.log
          test.log
          validation.log
  engine/
    bevy/
      core/
        2026-12-27_14-20-00/
          build.log
          test.log
          validation.log
      rendering/                         focused subsystem checks
      ecs/
```

These are illustrative paths. Write only files for stages that actually run.
Keep logs as plain, separate files directly inside the timestamp folder.
Use names such as `client.log`, `server.log` and `worker.log` for separate
processes. No archive, combined project log or extra per-stage folders are
needed to read a run.

## Three matching trees

Keep the **same relative path and run folder** in all three trees. Change just
the first directory to move between logs, scratch state and results.

| Root under `.data/` | Example suffix | Contents |
| --- | --- | --- |
| `logs/` | `addons/rust/movement/<run>/` | Loose human-readable logs |
| `testing/` | `addons/rust/movement/<run>/` | Test worlds, temporary inputs and actual outputs |
| `validation/` | `addons/rust/movement/<run>/` | `result.json` and any structured measurements |

## Run history

Use UTC in `yyyy-MM-dd_HH-mm-ss` format. Add `_02`, `_03` and so on only when
a name already exists. Keep precise timestamps in the JSON receipts.
Allocate the run name once per invocation
and propagate it to each subject. Reserve a fresh name on collision. Give
retries fresh folders. Never overwrite a previous run or infer success from
the newest timestamp. Create directories only when used.

Use `--label=physics-fix` to get a name such as
`2026-12-27_14-02-31-physics-fix`. Use 1–40 lowercase ASCII
letters or digits with optional single hyphens between words. The label
travels with the run across logs, staged tests, results and matrix links.
Labels do not rename source packages or compiled modules.

The launcher applies the same retention policy to `build`, `test`, `addons`,
`check` and `check-addon`. By default keep the newest **five completed runs
per subject**, counting labeled and unlabeled runs together. Passing, failed
and blocked runs count. Use a positive `--keep=N` for a different limit
on that invocation. A later invocation uses the default again. This limits
the number of runs, not their size in bytes.

After results are written, trim older matching run folders under `logs/`,
`testing/` and `validation/` for the subjects involved. Retain each language
independently. A Rust-only check never trims C# history. Leave incomplete
runs, unrecognized layouts, ambiguous paths and links alone. Keep build caches,
toolchains, exports, source and team records outside this policy. A label
does not pin a run. Record lasting decisions and essential acceptance results
outside disposable local history.

Use [the launcher](../tools/xmake.ps1) for automatic history management.
The [retention helper](../tools/retention.ps1) reports runs and folders
removed and items skipped. Run `.\tools\tests\run-history.ps1` to check the
policy against disposable fixtures without altering existing history.

## Subject paths across the project

| Subject | Relative path before `<run>/` | Scope |
| --- | --- | --- |
| Addon | `addons/<language>/<addon-type>` | One independent package, e.g. `addons/cpp/movement` |
| Experience | `experiences/<experience-id>/<suite>` | Composition, startup or multiplayer |
| Native Bevy | `engine/bevy/core` | Whole vendored Bevy engine, independent of WRECKSHOP |
| Bevy subsystem | `engine/bevy/<subsystem>` | Focused checks such as ECS, rendering or UI |
| Other engines and integrations | `engine/<component>/<suite>` | Rapier 2D or 3D, Lightyear or Bevy Replicon |
| Wasmtime | `engine/wasmtime/<suite>` | Whole runtime under `core`, focused suites separately |
| Game host | `game/platform/<suite>` | Client, shared, server or combined host behavior |
| Game worker | `game/runtime/addon-worker/<suite>` | Worker process and ABI checks |
| Editor | `editor/<module>` | Planned interface, viewport, input, scene, assets and play checks |
| Shared Wasm support | `sdk/<component>` | ABI, dotnet, Luau or QuickJS adapter |
| Tooling | `tools/<tool>/<suite>` | Setup, compiler, packaging or launcher checks |
| Website | `website/build` | Static site build and guide checks |
| Workspace | `workspace/<suite>` | Combined Cargo, addon matrix or integration summary |

Use stable lowercase IDs. All eleven languages have separate paths even when
they share a runtime. Use the [catalog](../tools/addons/catalog.psd1) IDs
`rust`, `c`, `cpp`, `zig`, `odin`, `c3`, `assemblyscript`, `csharp`, `luau`,
`javascript` and `typescript`. Resolve aliases before creating directories.
For the existing `movement-rust` package the language is `rust` and the type
is `movement`. Use the manifest and a stable suite mapping, never a filename
split. Give distinct packages in one language distinct type IDs where needed.
Keep the full package ID, version, realm, platform and profile in the receipt.

For a matrix, write each child's results under its own subject. Put the index
in `validation/workspace/addons/<run>/result.json` with relative links to the
children. Keep a shared prerequisite's log with its owner, such as
`logs/game/runtime/addon-worker/build/<run>/build.log`. Record a prerequisite failure once
and mark affected children blocked. Never copy a shared result into each
language as a pass.

## Native Bevy core

Give the whole engine a dedicated runner targeting `engine/bevy/Cargo.toml`.
Record the vendored revision, local changes, selected workspace members,
features, target, toolchain and exclusions. Keep build and test output together
under `logs/engine/bevy/core/<run>/`. Record actual coverage and skipped or
unsupported checks under `validation/engine/bevy/core/<run>/result.json`.
Report partial coverage explicitly. A single crate, a headless host test, the
root Cargo workspace or an addon run cannot satisfy whole-engine verification.
Report GPU and windowed behavior only when exercised.

## Source and generated state

Keep [package sources](design.md#package-layout), realm boundaries, test
fixtures, expected values, manifests, setup scripts and this plan in Git.
Preserve upstream layouts. The language-first paths organize generated runs
to match package source paths. Keep all generated files in ignored
`.data/`. Use `build/` for intermediates, `exports/` for finished artifacts,
`tools/` for installed SDKs, `cache/` for reusable inputs, `tmp/` for scratch
and `team/` for disposable coordination. Shared caches and compiler-managed
directories retain their native structure. No essential setup depends on
these directories surviving.

## Implementation and acceptance

The [run helpers](../tools/runs.ps1) provide the common paths for workspace,
worker and addon commands. Keep old CLI selectors working. For changes to the
layout, check one addon, a full matrix and a retry. Include a checkout path
with spaces, an empty output root and two runs started in the same millisecond
when testing path handling. Confirm that earlier evidence survives.

The native Bevy core and focused subsystem runners are planned separately.
Give them their own subjects when implemented. Apply the same helper to new
producers, including future live experience checks. Keep the [launcher
guide](wasm.md#current-launcher-outputs) aligned with verified behavior.

Each result records subject, run ID, UTC start and finish, source and input
identity, command, exit status, counts, skipped cases, relevant hashes and
relative log paths. Distinguish passed, failed, blocked and interrupted runs.
Missing or incomplete evidence stays unverified.
