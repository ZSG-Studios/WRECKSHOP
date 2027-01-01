# WRECKSHOP team in Codex

Use the [team procedure](team.md) for an authorized swarm. Keep the
[Claude Code sessions](team-claude.md) stopped during a Codex takeover.

Apply [parallel assignment](team.md#parallel-assignment) at startup, on
recovery, with every message and at handoff. For large tasks with independent
parts, each parent must dispatch permitted subagents together. Respect
explicit permission requirements for the current task, pauses and role
limits. Record any exception in the owning handoff. Verify pickup from
actual work and consolidate results once without polling. Cross-chat
messaging requires separate explicit authorization. Use [Short wakes](plan/delivery.md#short-wakes)
for direct chat and authorized cross-chat delivery, including Warden, helper
and non-issue assignments. Keep scope, instructions and evidence in the
assigned file and consult only changes on resume.

For issue work, follow [issue records](team.md#issue-records). The assigned
writer keeps the current overview, repair, review, verification and dated
history in `markdowns/issues/WS-###/`. Warden derives the index from those
overviews. Use existing Codex handoffs, workflow crew records and the queue
for assignment, pickup, release and evidence locators. Preserve historical
records and original receipts. Put new issue facts, measurements and later
corrections in the issue folder. Stage acceptance can link its closed proof.
At an authorized publication handoff, Warden applies [Publish issue archives](team.md#publish-issue-archives).
Confirm UTC admissions from the canonical overviews, archive eligible closed
text, derive the index, and check both before staging. Finished-day archives
stay immutable and the current UTC day is provisional. Use the released
image digest with `xmake ws -P tools/workflow/main --offline --cli-sha256=<released-digest> codex <issue-command>`.
No timer is needed.

### Dispatch during an authorized stage

Apply [integration ownership](team.md#integration-ownership) to manual and
scheduled assignments alike. Compare returned files and receipts with the
requested outcome. Record a verified writer release separately from the
owner's responsibility for focused proof. If a checker landed without its
producer, keep the original issue open and schedule the missing producer
immediately.
During a [repair batch](team.md#repair-batch-rule), assign independent
producer and consumer source work together. Use retained receipts to prepare
the next consumer while its fresh input is pending. Give the issue's next
check and release trigger in its overview. Link it from the blocked step
and retain the operational prerequisite in the schedule. MAIN checks the
current release before execution.
In the same active turn, MAIN matches newly ready work against free owners
and authorized helper capacity. Start the independent work before waiting.
When cross-chat delivery is unavailable, use permitted in-thread subagents
for disjoint work within the current owner's scope. Keep restricted work
with its authorized owner. Do not resend or route around a denied action.

Record the actual start or operational dependency for every ready slice in
the existing schedule, with its issue or evidence locator. A proposed assignment or a
completed review alone cannot establish pickup. Before ending an authorized
turn, reconcile any newly returned work and account for unstarted slices.
This procedure runs inside an active turn. It does not wake an idle chat.

Apply [coordinator-only execution](team.md#coordinator-only-execution)
before dispatch. Watchdog applies [operational intake and transfers](team.md#watchdog-intake-and-transfers)
within authorized monitoring. It reads only changed pointers, matches
revision and pickup, and accepts a preauthorized transfer only after actual
pickup at the exact destination. It retires superseded or verified-closed
signals while preserving their originals. Keep it outside the schedulable
worker pool. MAIN retains grants and tests. Warden retains closure, index
and Git ownership.

## Role directory

WRECKSHOP has 44 permanent Codex chats, including 32 core roles and three
each in Workflow, Daybreak support, Foundry and Art.
The four control chats use
`WRECKSHOP · <role>`, except Daybreak, titled `WRECKSHOP · Daybreak · Lead`.
Keep its queue key `Daybreak`. Worker titles use `WRECKSHOP · <team> · <role>`.
Use `Foundry Validation` for `WRECKSHOP · Foundry · Validation` and keep
`Validation` for Workflow. Other worker roles use their names as queue keys.
Confirm the local project, thread ID, actual
Git root, branch, model and latest turn before assignment. Store the IDs
and any working directory overrides in the ignored local roster. Rebuild
that roster from the live project when missing. Never recreate a former
checkout, swap projects or create substitute chats for a paused role.

| Team | Role | Primary responsibility |
| --- | --- | --- |
| Control | MAIN | Architecture, priorities, reservations, cross-component conflicts, test release and acceptance |
| Control | Voice | Planning with the user and open product decisions. Excluded from worker assignments |
| Control | Warden | MAIN progress, authorized workflow audits and repairs, assigned Git checkpoints |
| Workflow | Tooling | Setup, Xmake, launchers, caches and tooling skill repairs |
| Workflow | Validation | Test selection, evidence, regression checks and validation skill repairs |
| Workflow | Coordination | Plan and rule consistency, communications, skill integration and handoffs |
| Control | Daybreak | Lead for permitted safety and security work and sole security hold decisions |
| Daybreak | Session Startup | Launch order, client readiness and reconnect sequencing |
| Daybreak | Worker Recovery | Worker lifecycle, restoration timing and shutdown coordination |
| Daybreak | Evidence Integration | Session records, timing observations and result collection |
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
| Foundry | Bevy Import | Bevy import of authored content |
| Foundry | Blender Export | Blender export of authored content |
| Foundry | Foundry Validation | Import and export conformance |
| Art | Characters | Character assets |
| Art | Materials | Material assets |
| Art | Props | Prop assets |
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

The three Workflow chats are a reusable support pool. Warden routes and
checks assigned repairs within the authorized audit and MAIN's reservations.
Keep them out of routine core product assignments and roster polling.
Use the same project chats for later assignments. A completed handoff
does not require an idle chat to keep running.

### Daybreak work distribution

At pickup MAIN reconciles the four Daybreak chats by exact project and title
against the local roster. Match only unarchived chats. When an ID changes,
verify the unique replacement and refresh the roster before routing. Never
transfer an active claim by title alone. Keep their configured models.
Record the verified checkout and role in the assigned file. For any different
default folder, explicitly target the project root on every command and
confirm the Git root and branch before edits. Preserve active writers.
Route independent ordinary work directly to the appropriate specialist or
available helper under the [batch rule](team.md#repair-batch-rule).
Only the lead takes sensitive operations and security decisions. Helpers
gain no special permissions. A shared incident does not require a shared
writer. For example, an independently editable readiness check, worker
timestamp and evidence reader can proceed together once their contract is known.

## Fast, independent checks

Use the [single batch procedure](team.md#repair-batch-rule) and
[review readiness](team.md#review-readiness). An active chat or a queued
message does not prove work started. Match the assignment to a current
turn and actual output. Use existing chats and records.

For a project audit, match the session roster by thread identity and project
membership. Reconcile both lists and deduplicate before counting. Include
project chats with legacy working directories. Verify the actual checkout
for work in those chats using the explicit current root. Keep the existing
threads and settings. Report active, idle and unloaded states separately
from observed work. Include Voice in a requested inventory only.

## Running one stage

Follow [stage boundaries](team.md#stage-boundaries) and the
[authorized loop](team.md#continuous-loop-when-requested). Reconcile existing
goals and holds on resume. Use [issue recovery](team.md#issue-recovery).
For active dependencies in that loop, MAIN can use `wait_threads` when
available. Target only assigned threads. Bound the wait by the remaining
time to the next one-minute reconciliation. On completion, attention or
timeout, return to [intake](team.md#parallel-assignment). Check changed
producer records even without a queue event. Match the turn to its evidence
before saving any returned cursor in the existing handoff. Use only that
thread's wait cursor as `afterCursor`. On loss, reconcile actual turns and
handoffs first. Never substitute a history pagination cursor. A timeout
grants no release. Keep private identifiers local. No automatic restart.
