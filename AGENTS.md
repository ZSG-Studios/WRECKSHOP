# WRECKSHOP agent guide

Start with [README](README.md), the [platform plan](markdowns/plan/README.md)
and the relevant [design](markdowns/design.md),
[Wasm](markdowns/wasm.md) or [upstream](markdowns/upstreams.md) guide. Read applicable
subtree instructions, especially [Wasmtime's rules](engine/wasmtime/AGENTS.md).
Verify the selected project and worktree with `git rev-parse --show-toplevel`,
`git status -sb` and `git rev-parse HEAD`. Use an explicit working directory
if a chat remembers an old path. Never recreate a former checkout. Keep EGP,
EGP-Wasm, their chats, approvals and generated data separate.
The ignored root `old/` holds local reference projects. Leave those projects
untouched. Never stage them or depend on their presence for builds or tests.

## Chats and authority

- Default to one chat. Complete the requested work and the smallest decisive check,
  then stop. Delegate only on explicit user request for the current task.
  A roster, queue, incoming handoff or prior goal cannot grant permission.
- Use **WRECKSHOP · Voice** for voice-mode planning and decisions with the user.
  Keep questions deferred to voice mode open until the user answers. Summarize
  confirmed decisions separately from proposals and unresolved questions.
  Exclude Voice from worker assignments and monitoring rotations.
- Route project questions through Voice. Check the full plan and confirmed
  decisions first. Record remaining choices in the plan for Voice to ask.
  Use the [Git handoff](markdowns/team.md#git-handoff) for Warden checkpoints.
- Keep routine updates, reviews and handoffs in the owning chat and local records.
  Read worker final replies. Use `send_message_to_thread` only when the user
  explicitly requests cross-chat messaging for this task. Never retry a denied
  send, relay it through another chat or bypass a hold.
- Use the [team procedure](markdowns/team.md) for assignments, handoffs and swarm
  work. Read the current local `.data/team/Sessions.md` and `Queue.md` when
  present. Monitoring, nudges, continued refill and persistent goals each need
  explicit scope. No automatic schedules. Stop on user pause, cancellation,
  budget limit or completion. Preserve progress on interruption.
- During delegated work MAIN coordinates architecture, scope, routing,
  integration decisions and final acceptance. MAIN maintains rules and records,
  checks focused diffs and evidence, and stays available to the user. Assign
  product edits, builds, tests, integration commits and retests to existing
  owners unless the user directs MAIN to execute a step. In solo work the
  current chat handles ordinary implementation and verification.
- Screen assignments, retries and reviews for sensitive work. Reserve permitted
  security and safety work for WRECKSHOP Daybreak, including access controls,
  secrets, untrusted inputs, sandboxing, network validation and capability
  enforcement. Separate independent routine work. If uncertain or inseparable,
  hold that part for Daybreak. On a flag, stop the affected step, record a
  redacted blocker and respect all approval and safety limits. A role grants
  no extra permissions. Leave Daybreak's chat and model unchanged.

## Modular layout

- Keep the [core game and Sandbox](markdowns/design.md#core-game-and-sandbox)
  independent. Build general addon tools, runtime services and authoritative
  operations in `game/`. Expose them through `sdk/`. Author Sandbox in
  `experiences/sandbox/` using the same public APIs, realm profiles, package
  rules, budgets and tests as any other creator. Keep its content, tool
  choices, HUD and gameplay rules out of the core. A blank experience must
  run with Sandbox absent. Test reuse across experiences as the SDK matures.
- Enforce the [Wasm gameplay boundary](markdowns/plan/core.md#wasm-gameplay-boundary).
  Only the native Rust platform loader connects gameplay to Bevy and its
  libraries. Run all executable experience, game mode and addon logic as Wasm
  guests through the same versioned public C ABI in editor play, clients and
  servers. This includes Sandbox and every first-party project. Only data,
  assets and WESL may ship outside Wasm as non-gameplay payloads.
- Follow [module ownership](markdowns/plan/bindings.md#module-ownership).
  Use EGP for requirements and regression cases. Check the pinned Bevy
  stack first. Keep native plugin registration in trusted platform code.
  Verify library bindings and give each feature one independently removable
  Rust module. Keep one implementation per job. Test that module through
  an existing Bevy plugin or thin adapter, then expose bounded operations
  through the public Wasm C ABI. Add missing capabilities there for reuse.
  Pure tooling functions need no Bevy plugin. Follow the
  [creator binding rules](markdowns/plan/abi.md) for typed, idiomatic calls,
  shared definitions, compatibility tests and measured overhead.
- Keep the [standalone editor](editor/README.md) in top-level `editor/`,
  alongside `game/` and `experiences/`. Use native Rust, GPUI Community Edition
  for desktop UI and Bevy crates for viewport rendering and input. Omit SDL3.
  Keep startup thin and organize editor features by responsibility. Follow
  the same naming, tooling and test layout as the platform. Reuse shared
  contracts through public interfaces. Keep editor dependencies out of the
  game and server. Document planned modules before creating source folders.
- Follow the [source map](README.md) and [package layout](markdowns/design.md#package-layout).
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
  Use the [language guide](sdk/languages/README.md) and the compiler catalog.
  Run `tools/tests/layout.ps1` after changing paths or adding a language.
  Test the affected consumers as well. Document planned modules until they
  have an implementation. Keep vendored upstream names unchanged.
- Give each addon a stable ID and one package in `addons/<language>/<type>/`.
  Use the canonical language ID and a lower-case, hyphenated type name.
  Put realm profiles in `client/profile.toml` and `server/profile.toml`
  and common logic in `shared/src/`. Do not duplicate identical implementations.
  Keep all eleven movement languages independently selectable. Never make
  one example depend on another. Keep compilers in the tooling catalog and
  package identity in `addon.toml`. Share SDKs and runtime sources.
- Add realm-specific sources when needed. `client/src/` handles presentation, input,
  cameras and prediction. `shared/src/` and `shared/schemas/` hold reusable
  deterministic logic and contracts. `server/src/` owns authoritative rules,
  physics decisions and persistence. Compile shared code into its consumers.
  Never share stores, memory, permissions or budgets across realms.
- Keep assets, WESL shaders, test inputs, expected outputs and validation
  definitions with their package. Use `tests/validation.toml` for the suite.
  Test each addon independently before testing its composition. Use
  `tools/xmake.ps1 check-addon movement-rust` for a single example.
- Compose experiences in `experiences/<id>/` via `experience.toml` and
  `client/profile.toml`, `shared/profile.toml` and `server/profile.toml`.
  Reference versioned addons instead of copying source. Check dependencies,
  interfaces, realm compatibility and grants separately. Keep maps, assets
  and integration tests local. Experience execution remains planned.
- Treat `.data/` as disposable and untracked. A fresh clone must contain all
  rules, manifests, source, test definitions, pins and setup procedures.
  Never require a previous run, roster or receipt to reconstruct the setup.
  Follow the [organization plan](markdowns/organization.md) for every new or
  migrated runner. Mirror `<subject>/yyyy-MM-dd_HH-mm-ss[-label]/` (UTC) under
  `.data/logs/`, `.data/testing/` and `.data/validation/`. Keep loose logs
  directly in the run folder, scratch state in testing and JSON in validation.
  Use `addons/<language>/<addon-type>/` for each language independently.
  Reserve `engine/bevy/core/` for whole native Bevy runs. Keep subsystem,
  host, worker and workspace checks separate. Use the common launcher for
  [run labels and retention](markdowns/organization.md#run-history). Keep the
  newest five completed runs per subject by default. Only the verified
  retention helper may retire old run history automatically. Keep active,
  incomplete, unrecognized and linked paths untouched.
  Reserve `exports/` for finished outputs. Never infer a pass from an older run.

## Source and execution

- Keep platform code under `game/` and all six upstream subtrees under
  `engine/`, including `engine/wasmtime/` and the optional desktop integration
  in `engine/bevy_steamworks/`. Preserve Steam-free local play and keep Steam
  services separate from transport and fair play. Use the same subject names in
  source, tooling, tests, docs and generated paths. Preserve upstream, Cargo
  and SDK conventions. Apply realm folders to code and profiles with realm
  responsibilities. Avoid empty placeholders and repeated folder names.
  Keep internal plans and procedures in `markdowns/`, public guides in
  `documents/`, site sources in `website/` and scripts in `tools/`.
  Preserve upstream pins, licenses, notices and local patches.
  Follow the subtree workflow. Do not mix upgrades into unrelated changes.
- Reuse Bevy for ECS, schedules, assets, scenes, game UI and rendering.
  Launch the client, editor and headless dedicated server on Windows and
  Linux with Bevy/wgpu Vulkan for graphics. Require all three products on
  Apple silicon macOS afterward, with Metal for graphics. Dedicated servers
  need no display or GPU. Android and iOS clients are required follow-ups.
  Android and iOS game clients require the same eleven-language addon API,
  packages, client behavior and protections as desktop. Missing functionality
  blocks that platform. Keep build, runtime and store verdicts separate.
  Follow-up dates, mobile editors and mobile servers remain uncommitted.
  For current verification, start on Windows. Use Windows alone for GPU
  tests, then Linux for CPU and headless work. Defer other graphics checks,
  including Linux software Vulkan. Keep them explicitly unverified until
  exercised. This affects test order only.
  Rapier handles 2D and 3D physics and actual character movement. Follow the
  [navigation plan](markdowns/plan/runtime.md#character-navigation) for Landmass
  with Rerecast, a separate 2D mesh input and multi-level 3D routes.
  Use [DuckDB](markdowns/plan/packages.md#one-database-engine) across all
  database roles. Keep offline and hosted stores separate where needed.
  Verify the selected integrations before claiming runtime support.
  Lightyear owns multiplayer with Replicon synchronization. The server owns
  shared state. Keep client, shared and server responsibilities distinct.
  Keep experiences and addons modular and independently testable.
- Match the public C ABI across host, worker and guests. Keep movement ABI v2
  unchanged. Isolate stores, memory and grants. The host validates bounded
  command batches before applying any effect and checks WESL assets before
  GPU use. Treat the eleven movement examples as fixtures. Require live
  evidence for host integration, denied permissions, stale handles, atomic
  rejection and worker recovery.
  Follow the [acceptance register](markdowns/plan/acceptance.md) for milestones.
  Keep confirmed WRECKSHOP decisions separate from inherited EGP goals,
  engineering trials and observed results. Keep new plan decisions in Git.
  Use the [line review](markdowns/plan/coverage/README.md) to find inherited
  edge cases and the [library register](markdowns/plan/libraries.md) to check
  Bevy features, Rust alternatives and the evidence needed for a native adapter.
- Use [Xmake workspace tasks](README.md#windows-x64) with the documented
  local Xmake directories. Keep the PowerShell 7.2+ launcher
  `tools/wreckshop.ps1`, Cargo and pinned portable compilers as the underlying
  tools on Windows x64. Use `doctor` for readiness, `build` and `test` for the locked
  workspace, and `--language=<id> check` for an affected fixture. Use the full
  matrix when shared changes warrant it. Use `--offline` with populated caches.
  Verify sources and hashes before use. Keep system PATH unchanged.
- Keep generated data under ignored `.data/`. One writer per file, Git index,
  artifact and environment, one heavy workload at a time. Preserve user edits,
  running jobs, open editors, unsaved state and loaded binaries. Reuse the
  matching session. Diagnose stale state before considering an authorized
  restart and explain the reason first. Never duplicate a live run.
- Use short diagnostics. Diagnose before retrying. Reuse matching evidence.
  Distinguish source inspection, compile, worker, host, GPU and multiplayer
  results. A vendored crate or enabled feature alone proves no runtime behavior.
  Do not publish, push, contact outsiders, delete user work or change accounts
  without user authorization. Keep private records and credentials out of Git.
