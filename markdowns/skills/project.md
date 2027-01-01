# Project requirements

These bind relevant changes. All test instructions are conditional on the [repair batch rule](../../markdowns/team.md#repair-batch-rule). The linked plan section has the detail and wins if
this summary falls behind. Bring conflicts to Voice.

**Order and scope**

- After MAIN records `STAGE-1 COMPLETE`, the next checkpoint is the
  [SDK foundation](../../markdowns/plan/sdk-tests.md#sdk-foundation). Require all
  nine editable movement starters before Stage 2 features. Preserve the
  original fixtures. Respect the stage pause and explicit resume rule.

- Follow the [stage order](../../markdowns/plan/delivery.md#first-run-and-parallel-work).
  Use the recorded [N0-REG inventory](../../markdowns/plan/results/N0-REG.md)
  when changing the workspace, loader or fixtures. Refresh affected checks
  when their inputs change. Start a check only when its inputs exist. A partial
  result stays partial and earns no early pass.
- Current WRECKSHOP decisions outrank inherited EGP choices. Take changes to
  features, compatibility, cost or release scope to Voice. Follow the
  [recorded decisions](../../markdowns/plan/decisions.md). Never settle a new
  question by assumption.
- Follow the [selection order](../../markdowns/plan/libraries.md#selection-order)
  before adding a dependency. Start with pinned Bevy features, then Rust, then
  a narrow native adapter. Prove the gap first unless the plan already confirms
  the library. Build one implementation until it works and remove what it
  replaces in the same change. Keep no second option or fallback path. Give each native library one owner and one build per target.

**Loading and packages**

- Never substitute Sandbox, movement or a default profile for a missing
  input. Name the missing dependency and keep the previous selection intact.
  A required provider blocks activation. An optional one reports unavailable.
- Add a public operation only for a [missing platform primitive](../../markdowns/plan/creator-api.md#reviewing-a-missing-operation).
  Prove it from Bevy, define it once, then generate all nine bindings. Put
  new gameplay rules in a guest contract. Never expose Bevy objects, native
  pointers, vendor handles, SQL or private Sandbox hooks.
- Never reuse a retired public ID. Version the ABI, SDK, packages, state and
  network protocol [independently](../../markdowns/plan/acceptance.md#release-and-compatibility).
- Meet the [EGP-Wasm lessons](../../markdowns/plan/runtime.md#lessons-carried-from-egp-wasm)
  in idiomatic Rust. Its code may be a starting point. Rewrite or refactor it
  instead of translating line by line. Write platform, host and worker code
  in Rust. Limit C and C++ to creator guests, interpreters, required
  shims and confirmed native libraries.
- Keep manifests on the current Serde and TOML path until the
  [Glaze migration checks](../../markdowns/plan/core.md#platform-data) pass.
- Run creator-written editor tools as Wasm guests. Keep authoring operations
  out of gameplay, including Play. The [editor core](../../markdowns/plan/editor.md#core-and-optional-tools)
  and exported projects must work with every extension disabled.

**Simulation and authority**

- Follow the [authoritative tick](../../markdowns/plan/runtime.md#one-authoritative-tick).
  Drive Bevy, Lightyear and Rapier from one 60 Hz setting. Step each active
  physics space once per committed tick. The authority never drops tick debt
  or blocks on a worker, disk or network. Clients may adjust their clock to
  stay in sync and must record each shift.
- The server decides shared effects. Recheck actor, grants, ownership and
  revision [at commit](../../markdowns/plan/service-boundary.md#admission-and-authority).
  Validate the whole request first. A rejected request changes nothing.
- Keep replicated fields local by default. Declare each one's audience and
  filter by it [before serialization](../../markdowns/plan/runtime.md#network-and-authority).
- Use persistent IDs for saved data and generation-checked handles for live
  objects. Reject stale handles after reuse, restart and reconnect. Never save
  a Bevy entity index or connection as identity.
- Use metres, kilograms, seconds and radians, right-handed with Y up and −Z
  forward. Label the sample tick on physics observations.
- Build client and server as [separate roles](../../markdowns/plan/runtime.md#before-the-first-session).
  The server's dependency graph excludes the plan's forbidden windowing, GPU,
  audio and editor crates. It needs no display or GPU.

**Players and presentation**

- Route input once, through protected controls, modal, tool, then world.
  Addons and effects never gain input rights or cover, capture or replace
  consent, recovery, microphone and [moderation controls](../../markdowns/plan/editor.md#game-ui-and-shader-assets).
- Render the main scene at native resolution in play and editor previews. No
  [upscaling, reconstruction or generated frames](../../markdowns/plan/editor.md#shader-assets).
- Meet the [accessibility requirements](../../markdowns/plan/editor.md#accessible-first-session)
  on every player and editor surface.

**Saves, safety and fair play**

- Follow the [save rules](../../markdowns/plan/packages.md#saves-and-services).
  Acknowledge a write only after durable publication. Commit an effect with
  its receipt. A timeout proves nothing, so reconcile by the original request
  ID and never resend the intent under a new one.
- Keep player saves and creator projects in durable storage outside `.data/`.
  Migrate copies and leave the original intact on failure.
- Run guest code only in the isolated worker. A failure never falls back to
  [in-process execution](../../markdowns/plan/runtime.md#guest-lifecycle-and-conformance).
  Write no custom cryptography.
- Keep diagnostics local. Preview and redact them before any disclosure.
- Keep [anti-cheat](../../markdowns/plan/core.md#fair-play) WRECKSHOP-owned and
  separate from server authority. A refusal, correction or addon fault alone
  is no evidence of cheating.

**Testing and evidence**

- [Scope validation to WRECKSHOP](../../markdowns/plan/delivery.md#dependency-validation).
  Test the integration we own. Exercise each exposed capability through
  its WRECKSHOP entry point and independently verify the resulting behavior.
  Investigate a library or plugin only after reproducing a failure and
  exhausting relevant checks and fixes on our side. Retest the original
  product path. Share compatible builds and verify [Cargo freshness](tooling.md#cargo-freshness)
  before crediting results.
- Follow the [evidence rules](../../markdowns/plan/acceptance.md#evidence-rules).
  Blocked, skipped, mismatched or missing checks stay open. Include a negative
  control that fails for the expected reason.
- [Freeze the expected cases](../../markdowns/plan/sdk-tests.md#define-the-expected-tests-first)
  before discovery and count each exactly once. A missing case fails.
- Write expected values independently. Never derive them from the code, binding
  or run under test. Check a guest's own pass against an
  [outside observation](../../markdowns/plan/sdk-tests.md#two-independent-verdicts).
  The observer never performs the action it checks.
- Changed inputs or a failed prerequisite invalidate the affected results.
  Keep failures. No retry, child pass or total may hide a mandatory gap.
- Keep separate results per target, role and evidence layer: source, build,
  headless, worker, live host, GPU, multiplayer and installed. Repeat mandatory
  checks on the final release artifacts.
- Have someone who did not do the work review it. Put lasting results in
  `markdowns/plan/results/`, since `.data/` is disposable.
- Set limits before measuring. Report server, normal client and crowded client
  [performance](../../markdowns/plan/acceptance.md#performance-method) separately.
  Launch requires 60 Hz at supported load, minimum client responsiveness and
  the applicable PERF-05 scaling evidence. The 128-builder yard and 1440p at
  144 Hz are stretch targets.
- Never subtract unsynchronized clocks or report missing, disabled or dropped
  [measurements](../../markdowns/plan/diagnostics.md) as zero.

## Modular layout

- Keep the [core game and Sandbox](../../markdowns/design.md#core-game-and-sandbox)
  independent. Build general addon tools, runtime services and authoritative
  operations in `game/`. Expose them through `sdk/`. Author Sandbox in
  `experiences/sandbox/` using the same public APIs, realm profiles, package
  rules, budgets and tests as any other creator. Keep its content, tool
  choices, HUD and gameplay rules out of the core. A blank experience must
  run with Sandbox absent. Test reuse across experiences as the SDK matures.
- Enforce the [Wasm gameplay boundary](../../markdowns/plan/core.md#wasm-gameplay-boundary).
  Only the native Rust platform loader connects gameplay to Bevy and its
  libraries. Run all executable experience, game mode and addon logic as Wasm
  guests through the same versioned public C ABI in editor play, clients and
  servers. This includes Sandbox and every first-party project. Only data,
  assets and WESL may ship outside Wasm as non-gameplay payloads.
- Follow [module ownership](../../markdowns/plan/bindings.md#module-ownership).
  Use EGP for requirements and regression cases. Check the pinned Bevy
  stack first. Keep native plugin registration in trusted platform code.
  Verify library bindings and give each feature one independently removable
  Rust module. Keep one implementation per job. Test that module through
  an existing Bevy plugin or thin adapter, then expose bounded operations
  through the public Wasm C ABI. Add missing capabilities there for reuse.
  Pure tooling functions need no Bevy plugin. Follow the
  [creator binding rules](../../markdowns/plan/abi.md) and [usability checks](../../markdowns/plan/sdk-tests.md#creator-usability) for typed, idiomatic calls,
  shared definitions, compatibility tests and measured overhead.
- Keep the [standalone editor](../../editor/README.md) in top-level `editor/`,
  alongside `game/` and `experiences/`. Build the editor as one native Rust
  Bevy app. Use Bevy UI and Feathers for authoring, with Bevy cameras, picking
  and input in the same app. Keep editor widgets and inspection tools out of
  the player and headless server. Omit SDL3 and any second desktop framework.
  Keep startup thin and organize editor features by responsibility. Follow
  the same naming, tooling and test layout as the platform. Reuse shared
  contracts through public interfaces. Keep editor dependencies out of the
  game and server. Document planned modules before creating source folders.
- Follow the [source map](../../README.md) and [package layout](../../markdowns/design.md#package-layout).
  Build the WRECKSHOP platform in `game/`. Keep startup in `game/main.rs`
  and put features under `game/client/`, `game/shared/` or
  `game/server/`. Client owns rendering, interface, input, camera and audio.
  Shared owns addons, experiences, gamemodes, networking, physics and schemas.
  Server owns simulation, sessions, permissions and persistence.
- The platform manages addon catalogs, game modes, experience selection
  and lifecycle. Keep host-side orchestration in `game/runtime/addon-host/`,
  the isolated process in `game/runtime/addon-worker/` and platform ABI types
  in `game/runtime/bindings/`. Preserve the `wreckshop-worker` CLI name.
- Keep creator-facing contracts in `sdk/abi/`, language support in
  `sdk/languages/`, guest adapters in `sdk/runtimes/` and shader guidance
  in `sdk/shaders/`. Keep compiler installation and orchestration in `tools/`.
  Use the [language guide](../../sdk/languages/README.md) and the compiler catalog.
  Queue the registered `layout` suite after changing paths or adding a language.
  Test the affected consumers as well. Document planned modules until they
  have an implementation. Keep vendored upstream names unchanged.
- Give each addon a stable `<type>-<language>` ID and one package in
  `addons/<language>/<type>/`. Read the ID from the manifest, never the path.
  Use the canonical language ID and a lower-case, hyphenated type name.
  Put realm profiles in `client/profile.toml` and `server/profile.toml`
  and common logic in `shared/src/`. Do not duplicate identical implementations.
  Keep all nine movement languages independently selectable. Never make
  one example depend on another. Keep compilers in the tooling catalog and
  package identity in `addon.toml`. Share SDKs and runtime sources.
- Add realm-specific sources when needed. `client/src/` handles presentation, input,
  cameras and prediction. `shared/src/` and `shared/schemas/` hold reusable
  deterministic logic and contracts. `server/src/` owns authoritative rules,
  physics decisions and persistence. Compile shared code into its consumers.
  Never share stores, memory, permissions or budgets across realms.
- Author WRECKSHOP character animations in Blender with Rigify. Keep the
  editable rig and controls in the source blend file. Export binary glTF
  (`.glb`) for Bevy with Always Sample Animations and Export Deformation
  Bones Only enabled. Verify the exported clips, bind pose and joint motion
  in Bevy against Blender before accepting an asset. A separate MakeHuman
  Game Engine skeleton is optional.
- Keep assets, WESL shaders, test inputs, expected outputs and validation
  definitions with their package. Use `tests/validation.toml` for the suite.
  Put inputs in `tests/fixtures/` and expected results in `tests/expected/`.
  Test each addon independently before testing its composition. Use
  [the Rust worker check](../wasm.md#independent-packages) for a single example.
- Put game modes in `experiences/`, content-only packages in `content/` and
  editor tools in `editor-tools/`. Create the last two with their first real
  package.
- Compose experiences in `experiences/<id>/` via `experience.toml` and
  `client/profile.toml`, `shared/profile.toml` and `server/profile.toml`.
  Reference versioned addons instead of copying source. Check dependencies,
  interfaces, realm compatibility and grants separately. Keep maps, assets
  and integration tests local. [Blank](../../experiences/blank/experience.toml)
  starts without a guest. Stage 1 [live hosting](../../game/server/mod.rs)
  supports the Rust movement fixture. Keep general experience switching
  separate from this proof.
- Treat `.data/` as disposable and untracked. A fresh clone must contain all
  rules, manifests, source, test definitions, pins and setup procedures.
  Never require a previous run, roster or receipt to reconstruct the setup.
  Follow the [organization plan](../../markdowns/organization.md) for every new or
  migrated runner. Mirror `<subject>/yyyy-MM-dd_HH-mm-ss[-label]/` (UTC) under
  `.data/logs/`, `.data/testing/` and `.data/validation/`. Keep loose logs
  directly in the run folder, scratch state in testing and JSON in validation.
  Use `addons/<language>/<addon-type>/` for each language independently.
  Record integration checks under the WRECKSHOP feature. Keep subsystem,
  host, worker and workspace checks separate. Use the common launcher for
  [run labels and retention](../../markdowns/organization.md#run-history). Keep the
  newest five completed runs per subject by default. Only the verified
  retention helper may retire old run history automatically. Keep active,
  incomplete, unrecognized and linked paths untouched.
  Reserve `exports/` for finished outputs. Never infer a pass from an older run.

## Source and platforms

- Keep platform code under `game/` and all six upstream subtrees under
  `engine/`, including `engine/wasmtime/` and the optional desktop integration
  in `engine/bevy_steamworks/`. Preserve Steam-free local play and keep Steam
  services separate from transport and fair play. Use the same subject names in
  source, tooling, tests, docs and generated paths. Preserve upstream, Cargo
  and SDK conventions. Apply realm folders to code and profiles with realm
  responsibilities. Avoid empty placeholders and repeated folder names.
  Keep internal plans and procedures in `markdowns/`, public guides in
  `documents/`, site sources in `website/` and scripts in `tools/`.
  Give each public guide a title, a description and a task the reader can verify.
  Preserve upstream pins, licenses, notices and local patches.
  Follow the subtree workflow. Do not mix upgrades into unrelated changes.
  Follow the [update policy](../../markdowns/upstreams.md#update-policy). Commits under
  `engine/wasmtime/` name no AI co-author, as its own rules require.
- Reuse Bevy for ECS, schedules, assets, scenes, game UI and rendering.
  Launch the client, editor and headless dedicated server on Windows and
  Linux with Bevy/wgpu Vulkan for graphics. Require all three products on
  Apple silicon macOS afterward, with Metal for graphics. Dedicated servers
  need no display or GPU. Android and iOS clients are required follow-ups.
  Android and iOS game clients require the same nine-language addon API,
  packages, client behavior and protections as desktop. Missing functionality
  blocks that platform. Keep build, runtime and store verdicts separate.
  Follow-up dates, mobile editors and mobile servers remain uncommitted.
  Follow the [portable pipeline](tooling.md#portable-pipeline) for all three
  desktop source paths now. Verify Windows x64 first, including the headless
  server, worker, CPU and hardware graphics tests. Defer Linux x64 and Apple
  silicon setup and execution until platform qualification resumes.
  Linux does not gate Stage 1 or entry
  into Stage 2. Keep all untested targets unverified and retain launch gates.
  Follow [platform boundaries](../../markdowns/plan/audit.md#platform-boundaries).
  Prefer portable Rust and Bevy APIs. Confine OS-specific calls and build
  dependencies to the owning adapter or target. Keep SDKs and data portable.
  Rapier handles 2D and 3D physics and actual character movement. Follow the
  [navigation plan](../../markdowns/plan/runtime.md#character-navigation) for Landmass
  with Rerecast, a separate 2D mesh input and multi-level 3D routes.
  Use [DuckDB](../../markdowns/plan/packages.md#one-database-engine) across all
  database roles. Keep offline and hosted stores separate where needed.
  Verify the selected integrations before claiming runtime support.
  Lightyear owns multiplayer with Replicon synchronization. The server owns
  shared state. Keep client, shared and server responsibilities distinct.
  Keep experiences and addons modular and independently testable.
- Match the public C ABI across host, worker and guests. Keep movement ABI v2's
  record layout and behavior. Use the `wreck_` prefix for every
  public symbol. Isolate stores, memory and grants. The host validates bounded
  command batches before applying any effect and checks WESL assets before
  GPU use. Treat the nine movement examples as fixtures. Require live
  evidence for host integration, denied permissions, stale handles, atomic
  rejection and worker recovery.
  Follow the [acceptance register](../../markdowns/plan/acceptance.md) for milestones.
  Keep confirmed WRECKSHOP decisions separate from inherited EGP goals,
  engineering trials and observed results. Keep new plan decisions in Git.
  Use the [fixture register](../../markdowns/plan/coverage/fixtures.md) to find inherited
  cases and the [library register](../../markdowns/plan/libraries.md) to check
  Bevy features, Rust alternatives and the evidence needed for a native adapter.
