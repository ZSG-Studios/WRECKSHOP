# WRECKSHOP team in Codex

Use the [team procedure](team.md) for an authorized swarm. Keep the
[Claude Code sessions](team-claude.md) stopped during a Codex takeover.

## Role directory

WRECKSHOP has 32 Codex chats. The four control chats use
`WRECKSHOP · <role>`. Worker titles use `WRECKSHOP · <team> · <role>`.
The role is the queue key. Confirm the local project, thread ID, actual
Git root, branch, model and latest turn before assignment. Store the IDs
and any working directory overrides in the ignored local roster. Rebuild
that roster from the live project when missing. Never recreate a former
checkout, swap projects or create substitute chats for a paused role.

| Team | Role | Primary responsibility |
| --- | --- | --- |
| Control | MAIN | Architecture, priorities, owner reservations, integration and final acceptance |
| Control | Voice | Planning with the user and open product decisions. Excluded from worker assignments |
| Control | Warden | Live pickup checks, assigned Git checkpoints and verified delivery |
| Control | Daybreak | All permitted safety and security work, including private data and protections |
| Core | Engine | Bevy, Rapier, Wasmtime and upstream integration |
| Core | Shared | Cross-role types, schemas and shared contracts |
| Core | Server | Authoritative simulation, sessions, saves and hosted services |
| Core | Client | Input, prediction, camera behavior, settings, audio, speech, accessibility and client diagnostics |
| Core | Networking | Lightyear, transport, replication and synchronization |
| Core | World & Physics | World state, physics, queries, units and deterministic fixtures |
| Core | Startup & Selection | Launch arguments, catalog, project choice and process lifecycle |
| Creators | Addons & Experiences | Packages, profiles, composition and experience layout |
| Creators | SDK & Bindings | Public operations, generated bindings, SDK examples and reference vectors |
| Creators | Wasm Host | Loader, host orchestration and public operation routing |
| Creators | Wasm Worker | Worker process, guest lifecycle and ABI conformance |
| Creators | Native Guests | Rust, C, C++, Zig, Odin and C3 guest fixtures |
| Creators | Managed Runtime | C# SDK, managed payload and runtime fixtures |
| Creators | Script Runtimes | AssemblyScript and Luau packages, adapters and fixtures |
| Studio | Rendering & UI | Bevy graphics, camera rendering, game UI and display checks |
| Studio | Editor | Standalone editor, authoring lifecycle and viewport integration |
| Studio | Assets & Shaders | Imports, asset pipelines, WESL and shader fixtures |
| Build | Tooling & Builds | Workspace tasks, build integration, capacity and orchestration |
| Build | Toolchains | Pinned compilers, setup, toolchain cache and target readiness |
| Build | Dependencies | Lockfiles, dependency inventory and notices |
| Build | Packaging | Cook, exports, installed layout and clean installation |
| Build | Reproducibility | Repeat builds, byte comparisons and path independence |
| QA | Testing & Validation | Test strategy, frozen expectations and independent case checks |
| QA | Engine Suites | [WRECKSHOP integration checks](plan/delivery.md#dependency-validation) and targeted diagnostics for unresolved failures |
| QA | Test Infrastructure | Runner behavior, failure reporting and test discovery |
| QA | Performance | Timing isolation, load measurements and scheduling estimates |
| QA | Evidence | Coverage accounting, result records and missing receipts |
| QA | Release QA | Fresh and warm verification, regression controls and release readiness |

The directory divides ownership. A role grants no permission to start work.
For an explicit swarm request, MAIN records the user's instruction, limits
and stop condition. Match the assigned turn to that request. A worker can
carry out its part without asking the user to repeat the request in each
chat. If the scope is unclear, pause the affected part and record what is missing.
For security concerns or holds, follow the [Daybreak procedure](team.md#security-holds-and-daybreak).
Consumer chats cannot impose a lasting security hold on Daybreak. Actual
platform restrictions, required approvals and user stops remain binding.
Use Astra 6.3 selectively for complex roles and Sol 6.2 otherwise. Keep
Daybreak's existing chat and model. Make requested changes in place. Never
recreate or archive a chat to switch models.

## Fast, independent checks

1. MAIN assigns only ready work. Name the exact input, output, owner,
   reviewer and stopping point. Voice stays outside the rotation. Daybreak
   takes all permitted sensitive work. Warden has the only assigned Git
   writer slot during a team checkpoint.
2. Assign one owner per [validation slot](team.md#build-capacity-and-acceptance).
   Run independent functional checks and reviews together. Record shared
   resource use and timing overlap. Honor process exclusions and reserve
   quiet windows for required isolated measurements. Reuse matching evidence.
   Keep owners with no useful job free.
3. Confirm the assigned turn ID and actual work. Read the final reply and
   its evidence. A queued message alone proves delivery at most. Report
   a failed send once and keep independent work moving. No helper chains.
4. Record a failure once, diagnose it and rerun affected cases after a fix.
   Keep prior attempts and repeat any mandatory clean, warm or release rows.
   MAIN checks exact case counts, exclusions and independent review before
   accepting the result.

## Running one stage

When requested, MAIN and Warden follow the
[stage boundaries](team.md#stage-boundaries) and
[live checks](team.md#continuous-loop-when-requested). Each checks its own
goal. MAIN owns acceptance. Warden checks the actual turns of MAIN and
all 29 other eligible chats, including Daybreak. Record missed pickups,
stalls and gaps. Keep private IDs and paths in local records.

At the accepted boundary, Warden records the last check, releases its
reservations and pauses its goal. MAIN verifies the handoff, reports the
result and pauses its own goal. On explicit resume, reconcile current
input revisions, open checks and goals before starting the next stage.
Never schedule an automatic restart.
