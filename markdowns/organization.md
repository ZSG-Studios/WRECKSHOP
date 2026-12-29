# WRECKSHOP organization plan

Use the same folder order for every build, test and validation run. Choose the
subject first, then the run. For addons, choose the language before the addon
type. Record dependency checks under the WRECKSHOP feature that uses them.

For agent work, apply the [repair batch rule](team.md#repair-batch-rule)
at each separate test start. The command sequences below show order only.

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
    play/               Local controls, camera, presentation and scripted sessions
    audio/              Reserved for sound
  shared/
    addons/             Addon and module profile types
    diagnostics/        Shared observations
    experiences/        Experience and realm profile types
    gamemodes/          Game mode definitions
    networking/         Client and server plugin setup
    physics/            Rapier 2D and 3D registration
    schemas/            Shared TOML parsing
    world/              Headless world package
  server/
    authority/          Authoritative commands and control changes
    live/               Live worker interaction and observations
    simulation/         Authoritative simulation and timing
    sessions/           Lightyear server plugin registration
    permissions/        Reserved for server permission policy
    persistence/        Reserved for saved state
  runtime/
    addon-host/         Offline catalog and realm selection
    addon-worker/       Wasmtime validation and explicit guest checks
    bindings/           Host types for the movement ABI
    launch/             Role and session arguments
    selection.rs        Local experience and module selection
    startup.rs          Guest-free lifecycle
    supervisor.rs       Server worker supervision
editor/                 Standalone native Rust editor, planned
  interface/            Bevy window, Bevy UI layout, Feathers panels and focus
  viewport/             Bevy camera, viewport bounds, picking and transform tools
  input/                Focus, mouse capture and routing to the active view
  scene/                Authored state, edit commands, undo and recovery
  assets/               Import recipes, previews and reimport workflows
  play/                 Isolated play sessions and test clients
sdk/
  abi/                  Shared guest ABI
  languages/            Language integration guides
  runtimes/             .NET and Luau adapters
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
tools/
  pipeline/core/        Shared Xmake Lua routing and platform identity
  pipeline/backends/    Windows, Linux and macOS host bindings
  pipeline/domains/     Named domain modules, native tools and pipeline data
  tests/suites/         JSON manifests, Lua coordinators and individual cases
markdowns/              Internal design, organization, setup and procedures
  plan/                 Platform roadmap, source audit and acceptance criteria
documents/              Public Markdown pages and task guides
website/                Astro and Starlight website sources
.data/                  Disposable local state
old/                    Ignored reference projects, independent of the workspace
```

The [world package](../game/shared/world/Cargo.toml) and
[blank experience](../experiences/blank/experience.toml) have separate
Stage 0 results for [headless simulation](plan/results/0A.md) and
[guest-free startup](plan/results/CORE-00.md).

[D-11](plan/decisions.md) sets `addons/`, `experiences/`, `content/` and
`editor-tools/`, with no `modes/` folder. `content/<id>/` and
`editor-tools/<language>/<type>/` appear with their first real package. Their
run subjects mirror those paths. See [package layout](design.md#package-layout).

Start at [game/main.rs](../game/main.rs) to trace startup. The offline catalog
can inspect embedded definitions. [Local selection](../game/runtime/selection.rs)
loads the chosen project's files. The client starts in Blank. The
[Stage 1 server](../game/server/mod.rs) hosts Movement with the Rust addon
in an isolated worker. See [live acceptance](plan/acceptance.md) for the
required multiplayer checks. Reserved paths mark future responsibilities.

The [editor](../editor/README.md) is a sibling of `game/` and `experiences/`.
The modules above are planned responsibilities. Create them as features land.
Use [editor subjects](plan/editor.md#editor-modules) for tooling and tests.
Keep editor layout and inspection state out of game packages and share the same import,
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
the [compiler catalog](../tools/pipeline/domains/build/catalog.json), then a stable lowercase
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
  game/
    runtime/
      addon-worker/
        build/
          2026-12-27_14-20-00/
            build.log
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
and propagate it to each subject. Give retries fresh folders. Never overwrite a previous run or infer success from
the newest timestamp. Create directories only when used.

**Claim each name atomically.** Use [Build's history module](../tools/pipeline/domains/build/history.lua)
to claim the run across its subjects before publishing receipts. Preserve
the claim and all active evidence through the last consumer.

Use `--label=physics-fix` to get a name such as
`2026-12-27_14-02-31-physics-fix`. Use 1–40 lowercase ASCII
letters or digits with optional single hyphens between words. The label
travels with the run across logs, staged tests, results and matrix links.
Labels do not rename source packages or compiled modules.

The launcher applies the same retention policy to `build`, `test`, `addons`,
`check`, `check-addon` and `website`. By default keep the newest **five completed runs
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
outside disposable local history, under [durable results](#durable-results).

**Subjects.** Retention trims only the subjects and packages that
[the expected inventory](../tools/tests/expected.json) marks current. A new producer is
complete once it is listed there and its runs are trimmed. Unknown and pending
subjects stay untouched.

A direct Cargo call can leave scratch output without a receipt. Preserve
that output. Use the [workspace task](skills/tooling.md#bootstrap-and-transition)
for recorded runs. Review retention results and exercise the
[history cases](../tools/tests/suites/build-run-history/)
on disposable fixtures. Preserve failed runs and all active reservations.

## Durable results

Keep the lasting record of each check in Git at
`markdowns/plan/results/<check-id>.md`. Create the folder with the first
result. The check's lead writes the record. Someone who did not do the work
reviews it.

Record the fields that the [evidence rules](plan/acceptance.md#evidence-rules)
require, plus the date, local diff identity, expected and executed counts, one
verdict per target and role, the reviewer and the recovery point. A rerun
updates the record and keeps earlier failures in it. Summarize the outcome
without raw logs, credentials, private data or machine paths. A record stays
readable after its `.data/` run is gone.

## Subject paths across the project

| Subject | Relative path before `<run>/` | Scope |
| --- | --- | --- |
| Addon | `addons/<language>/<addon-type>` | One independent package, e.g. `addons/cpp/movement` |
| Experience | `experiences/<experience-id>/<suite>` | Composition, startup or multiplayer |
| Game host | `game/platform/<suite>` | Client, shared, server or combined host behavior |
| Game worker | `game/runtime/addon-worker/<suite>` | Worker process and ABI checks |
| Editor | `editor/<module>` | Planned interface, viewport, input, scene, assets and play checks |
| Shared Wasm support | `sdk/<component>` | ABI, dotnet or Luau adapter |
| Tooling | `tools/<tool>/<suite>` | Setup, compiler, packaging or launcher checks |
| Website | `website/build` | Static site build and guide checks |
| Workspace | `workspace/<suite>` | Combined Cargo, addon matrix or integration summary |

Use stable lowercase IDs. All nine languages have separate paths. Use the [catalog](../tools/pipeline/domains/build/catalog.json) IDs
`rust`, `c`, `cpp`, `zig`, `odin`, `c3`, `assemblyscript`, `csharp` and `luau`.
Resolve aliases before creating directories.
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

## Dependency checks

Use the [WRECKSHOP consumer checks](upstreams.md#wreckshop-consumer-checks).
For example, keep the headless Bevy world check under `game/platform/world`
and viewport results under `editor/viewport`. Record the dependency revision,
local patches, enabled features, target and role with the observed behavior.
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

Use the [shared build domain](../tools/pipeline/domains/build/) for workspace,
worker and addon commands. Keep old CLI selectors working. For changes to the
layout, check one addon, a full matrix and a retry. Include a checkout path
with spaces, an empty output root and two concurrent launches in the same
millisecond, which must end with two complete runs. Confirm that earlier
evidence survives.

Follow the same path and receipt rules for new producers, including live
experience checks. Keep the [launcher guide](wasm.md#current-launcher-outputs)
aligned with verified behavior.

Each result records subject, run ID, UTC start and finish, source and input
identity, command, exit status, counts, skipped cases, relevant hashes and
relative log paths. Distinguish passed, failed, blocked and interrupted runs.
Historical `listed` receipts name tests without proving they ran.
Missing or incomplete evidence stays unverified.

### Receipt fields and counts

Receipts identify source by commit, dirty flag, local diff hash and pin hashes,
and record host OS, target, features, product role, compiler and linker
versions, artifact hashes, skip reasons, duration, free space and peak volume
use. The disk figure samples the whole volume, so other processes count too.
A value that cannot be read is stored as `missing:` with the reason. A build or
test cannot pass without its compiler and artifact identities.

`layout`, `build`, `test`, `world` and addon package receipts list their inputs and
hashes. `stale` reports which retained results no longer match the checkout and
marks a receipt that did not pass. It names a receipt it cannot read as invalid
and still lists the rest. Each receipt is written beside its place and renamed
over it, so a stopped run cannot leave one cut off.
Matrix receipts hold no inputs of their own, so `stale` reports them as such;
read their package results. `layout` counts expected, executed, passed and
failed cases, `test` compares Cargo's test names by test binary and then the
`--catalog` output, and addon matrices count expected, selected, executed,
passed, failed and blocked packages.

A run fails when its executed cases differ from the expected set or when it
executes none. Exit code 0 alone is not a pass.

### Stage 0 runs

The table maps original checks to workspace selectors. Check the
[owning route](testing.md#first-party-ownership-map) before use. A
compatibility name alone cannot establish that its port is complete.
Treat aliases and their product receipts as required behavior pending
parity proof. Keep the original acceptance record separate.

Tooling & Builds adds each planned selector, subject and receipt before the
check that needs it. The lead runs the check and writes its
[durable result](#durable-results). `run-history` and `upstream` write no
receipt.

| Check | Lead | Run subject | Command |
| --- | --- | --- | --- |
| N0 | Tooling & Builds | `workspace/baseline` (planned) | Existing `doctor`, `upstream`, `layout`, `build`, `test` and `check` through `xmake ws` |
| N0-REG | Testing & Validation | `workspace/discovery` | `xmake ws --offline test-suite layout` and `xmake ws --offline test-suite discovery` with the original receipt obligations |
| Windows LLVM target | Tooling & Builds | `workspace/target` | `xmake ws --offline test-suite build-target` after a build, retaining the required target receipt |
| R0 | Testing & Validation | `workspace/consumers-built`, `workspace/consumers` | [Run the built checks before the consumer review](#reproduce-r0-after-clearing-local-data) |
| 0A | Engine | `game/platform/world` | `xmake ws --offline test-suite native-world`, building with `-p wreckshop-world` alone |
| CORE-00 | Addons & Experiences | `experiences/blank/startup` | `xmake ws --offline test-suite launch-startup` with [startup inputs](testing.md#inputs-to-preserve) prepared under the release |
| 0B-REF, Stage 0 Rust subset | Shared | `game/runtime/addon-worker/abi` | `xmake ws --offline test-suite native-abi` with original full worker obligations |

N0 needs no new runner. Until its subject exists, record the existing runs'
IDs in `markdowns/plan/results/N0.md`. A workspace build merges features, so
it cannot stand in for the isolated 0A build.

R0 keeps its material out of what ships. The inherited archive stays in the
ignored root `old/`, read-only and optional. Comparisons live in
`tools/tests/` and in the run folders of `workspace/consumers` and
`workspace/consumers-built` under `.data/`, never under `addons/`,
`experiences/`, `game/` or `sdk/`. The `consumers` command checks this.

### Validation scope and recovery

On Windows x64, begin in the primary `main` checkout with the reviewed
[Build installation and locked caches](../tools/pipeline/domains/build/README.md#bootstrap).
The [controller](../tools/pipeline/domains/build/lifecycle_bridge.lua)
uses the primary toolchain to build its locked Rust helper offline.
The selected child uses the checked workspace Xmake image. Keep the
independent bootstrap outside the installation it populates. An isolated
data root can start empty even though the controller needs these inputs.

Use `xmake ws --offline --inputs=<file.json> validation-lifecycle` from
the primary context. Supply a separate JSON object for each action with
`action`, `slot` and the fields below. See the [isolated interface](../tools/tests/suites/README.md#isolated-validation)
and [step checks](../tools/pipeline/core/slot.lua). Never set or clear
child variables to enter a slot or bypass a refusal. Only the controller
can start `ws-slot`. Its restricted `ws-slot-fixture` child serves copies
under the selected layout step. Neither task accepts arbitrary work.

| Action | Additional fields | Required evidence |
| --- | --- | --- |
| `init` | `job`, `phase`, `peak`, `floor`, `scopeSha` | Stable job key, exact peak and free-space floor in bytes, approved scope digest and fresh registration |
| `consume` | `job`, `argv`, optional boolean `last` | Matching ticket, running step, isolated workspace, log and completed result. Use `"last":true` only for the final consumer. |
| `recover` | `scopeSha` | Original approved scope and confirmed exit of every consumer of an interrupted, unfinished slot |
| `complete` | `scopeSha`, `planSha` | Matching scope and separately reviewed, unchanged cleanup plan for the unfinished slot |

Before allocation save the reviewed scope in
`.data/tmp/validation-lifecycle/<slot>.scope.json`. Bind `slot`, `job`,
`phase`, cleanup `mode`, owned `roots` and `retain` exclusions to its exact
bytes. Use uppercase SHA-256 digests. For workspace build and test include
the independently reviewed [privateHelper object](../tools/pipeline/domains/build/README.md#selected-workspace-build-and-test)
before signing off the scope. It binds the owner, ticket, phase, image,
target, sources, Cargo inputs, compiler and linker. Only `empty` and
`cache-only` allow that pair. Build publishes the helper and provenance.
Test must verify that successful step and stage its image beside the
harness. Never compile a substitute in test or borrow a primary image.

A final or failed consumer starts teardown. Preserve the original outcome,
terminal record, logs, plan and retained evidence. Choose the
[cleanup approval policy](../tools/pipeline/domains/build/README.md#cleanup-approval)
before allocation. Use `"mode":"apply","requirePlanApproval":true` when
separate plan review is required. Only explicit advance authorization
allows automatic cleanup of a fresh plan under the same lock. A saved
plan or interrupted teardown always needs separate review before removal.
For `awaiting-plan-approval`, retain the reservation until independent
review releases the exact plan. Only then use `complete` with the original
`scopeSha` and approved `planSha`. A proposed digest grants no authority.
Preview cannot remove files. Never edit the approved scope or recover a
finished slot. Reconcile unfinished ownership and capacity under
[build outputs and release](team.md#build-outputs-and-release).

### Clean setup on main

Follow [build admission](team.md#build-capacity-and-acceptance) before
allocation and the [invocation check](team.md#invocation-check) before
each step. Use a fresh lowercase slot name for each phase. Initialization
registers `.data/tmp/validation-<slot>/`. Account for outstanding
reservations, combined peak bytes, free-space floor and output conflicts.
Keep the revision, phase, seed inventory, step identities and receipts.
A fixture result never authorizes allocation.

For the [Windows baseline](plan/audit.md#build-readiness), submit each
admitted step separately as an argument array, for example
`["--offline","catalog","movement-rust"]` or
`["--offline","startup","blank"]`. The selected driver runs offline
and takes no external suite inputs. Preserve the required order of
`setup`, `doctor`, `layout` (including discovery), `build`, `test`,
`catalog`, `check` and full `startup blank`. Save cold evidence before
the warm `build`, `test` and `check`. A selected `check-addon` can
isolate one package while the full matrix remains required.

- An `empty` registration supplies no downloads. Offline setup needs
  staged archives. Keep a clean first-download obligation open until an
  authorized route can perform it. A primary `--fetch setup` run cannot
  qualify the isolated baseline.
- For `cache-only`, stage only pinned downloads and the locked Cargo
  registry, archive and Git inputs under the registered cache. Preserve
  their relative paths. Never seed installed tools or built outputs.
- For `missing-archive`, use another fresh registration. Retain the
  Xmake archive and omit one required tool archive. Require the offline
  refusal to identify that archive. Preserve the failure and teardown
  evidence. Never treat another missing prerequisite as the control.

Stop on a failed prerequisite or changed authority. Use the primary
workspace separately for target and consumer checks.

### Native Unix slots

The [Build capability check](../tools/pipeline/domains/build/slot_unix.lua)
limits Linux x64 and Apple silicon macOS to offline `setup` and `doctor`
consumers. Check the [host dispatch](../tools/pipeline/core/slot_host.lua)
and the installed controller before allocation. Native qualification remains
pending. The Windows baseline and helper approval do not transfer.

Follow [Build's Unix scope and seed requirements](../tools/pipeline/domains/build/README.md#selected-unix-installation).
The scope uses `slotTools` and excludes `privateHelper`. Match `Linker`
and `LinkerSha256` in the parent inputs for `init` and `consume`. On macOS
also match the reviewed `sdkRoot` in `SDKROOT`. Keep child overrides empty.
Doctor and warm setup require the original successful setup in that slot.
Preserve its installation records and step receipts. Use the same admission,
retention and teardown rules above.

### Reproduce R0 after clearing local data

From the checkout root, follow the [Windows setup](../README.md#windows-x64).
After recording reference hashes, rebuild the current products with the
default features in that checkout. Use the reviewed implementation of each
workspace command, retaining the matching attempt and artifact identities.

```text
xmake ws --offline build
xmake ws --offline test-suite build-target
xmake ws --offline --rebuild check
xmake ws --offline consumers-built
xmake ws --offline consumers
```

Stop on a failed prerequisite. Open R0 work keeps the last command blocked.
Once the seven checks and three rewrites close, their shared result names
`workspace/consumers-built`. The check resolves the newest local attempt
and verifies its run, inputs, expected cases and outcome. A missing, stale,
ambiguous, incomplete or failed attempt requires a fresh successful run.
Never copy a receipt into a different run folder to make it pass.

Keep the reviewed run ID, tested revision and receipt digest in the
[durable results](plan/results/). A new checkout produces its own evidence.
Deleting local history never changes what the original review established.

R0 finds its entry points and vectors as text in the sources, without their
comments. Code inside a plain string, or switched off by `#if 0` or `cfg`, still
counts. Only the built checks show that such code runs.

The build path check looks for Windows, WSL, MSYS, long UNC, `/home/`, `/Users/`
and `/root/` forms, and for the real checkout and profile folders. It does not
find `//server/share`, `/tmp`, short names such as `D:\DEVELO~1`, drive-relative
paths, a flag joined to another folder (`-I/home/...`), doubly escaped or JSON
forms or percent-encoded paths. A large compressed file can be reported by
chance. Harmless text shaped like a path is reported too, which is accepted.
