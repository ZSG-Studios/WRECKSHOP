# Check order and owners

[Milestones](README.md#delivery-order) · [Acceptance criteria](acceptance.md) · [Decisions](decisions.md) · [Team procedure](../team.md)

Starting with only the published repository? See [Recover on another PC](#recover-on-another-pc).

Use this order to decide when a result can count. Independent source work
can start when authorized inputs exist. Every test requires the current
[batch release](../team.md#repair-batch-rule). **Stage** is the functional decision point for
the indicated scope. The [acceptance register](acceptance.md) gives the
development window, required observations and failure cases. Repeat mandatory
checks on matched release artifacts before claiming support for a target.

The lead is the responsible discipline. MAIN coordinates acceptance, Testing
& Validation checks the evidence and Daybreak owns the applicable defensive
review. The table assigns no live work. Each specialist
[integrates its own outputs](../team.md#integration-ownership). Keep one
writer per output and separate results for each target and role.
Use [parallel repairs](#parallel-repairs) for assignments and release.
Follow [coordinator-only execution](../team.md#coordinator-only-execution)
for each command. MAIN releases the batch and specialists operate it.

Nobody reviews their own result. MAIN names a reviewer who did not do the
work, including for checks that Testing & Validation leads. Durable records
follow the [evidence rules](acceptance.md#evidence-rules).

## Dependency validation

For each capability, name the WRECKSHOP entry point, the integration we
own and the observable result. Use the real product configuration. A test
calling a vendor API or its Bevy plugin directly cannot establish that our
wiring works. Verify each applicable surface separately as it becomes available.

- **Gameplay addons.** Run a real Wasm guest through the public SDK, binding,
  C ABI and host adapter. Compare the guest's result with an independent
  observation of the actual Bevy world or service. A rejected request must
  report the expected error and leave state unchanged. Follow the
  [two independent verdicts](sdk-tests.md#two-independent-verdicts).
- **Editor.** Exercise the actual editor action or [Wasm authoring extension](sdk-tests.md#wasm-authoring-tools).
  Check the resulting document or preview independently. For persisted edits,
  reopen the project. For exported changes, verify the effect in the stock
  game without the authoring extension. Failed edits preserve prior content.
- **Platform.** Exercise WRECKSHOP's own registration, systems, adapters,
  workers and tools. Keep required role, platform, packaging and isolation
  checks. Record unavailable surfaces as pending. A native check cannot
  grant an SDK or editor pass.

For example, use WRECKSHOP's networking registration to exercise Lightyear's
client and server plugins and the Replicon path. The headless startup check
only proves initialization and updates. Require the connected session at
LIVE-01 for replication, prediction and correction. An upstream suite cannot
substitute for either result.

Exclude upstream suites from routine dispatch. First reproduce the failure
through WRECKSHOP. Check our configuration, feature selection, scheduling,
bindings and adapter logic as applicable. Try and verify relevant local fixes.
Only if the problem remains unresolved, record what ruled out our side or
left the cause uncertain and isolate the suspected library behavior with
the smallest targeted test. Verify any fix through the original product path.
An upstream result alone neither passes nor blocks a product gate.

For existing queues, reconcile old suite entries against the consumer map
before dispatch. Retain prior failures and mark excluded cases out of scope,
never passed. Preserve the original inventory and identify replacement
evidence for each applicable requirement before accepting a revised list.

Group compatible jobs under [`xmake ws`](../skills/tooling.md) in the same
checkout and Cargo target directory. Follow the [test authoring guide](../testing.md)
for shared suites and selectors. Reuse the workspace build across consumers. Keep a single writer
per output. Verify [Cargo freshness](../skills/tooling.md#cargo-freshness)
on the selected executable. Do not force feature or profile changes for
cache hits. Run from the main checkout only. Separate
output directories for clean builds and concurrent writers. Apply mutation
controls to disposable fixtures. When a test needs distinct source paths,
vary the relevant fixture paths and verify that the intended input varies.
If that cannot reproduce the condition, keep the test open.

## Parallel repairs

[Recover the existing schedule](../team.md#issue-recovery) and apply
[parallel assignment](../team.md#parallel-assignment) across all stages.
At startup, on recovery, with every message and at handoff, apply the
[parallel scheduling target](../team.md#parallel-assignment) to every
assignment. Delegate independent parts of substantial tasks concurrently to
subagents wherever authorized. Preserve existing claims and holds. Record
exceptions, verify pickup from actual work and return one consolidated
result without polling.

The [batch rule](../team.md#repair-batch-rule) governs review and every
start, including [diagnostic admission](../team.md#diagnostic-admission).
Diagnostic results cannot qualify a check. The [repair clock](../team.md#two-minute-repair-loop)
grants no exception to a hold.

Follow the [live procedure](../team.md#live-test-turnaround) for frozen
inputs and the [capacity rules](../team.md#build-capacity-and-acceptance)
for resource conflicts. At handoff reconcile open issues against the stage
criteria. Keep proposals, integrated fixes and live proof distinct.
Use the [derived issue register](../issues.md) to find the owning
issue overview. Keep the finding, repair, review, verification and history
in that folder. Operational handoffs carry the issue and evidence pointers,
the active reservation and the release identity.

## Recover on another PC

The published revision must explain what to build, which roles own the work,
what passed and where to resume. No private chat, old machine path or
previous session is a prerequisite for reading or updating the public project.

### What to keep in Git

- **Product.** Keep source, editable inputs, manifests, dependency pins,
  setup instructions and exact check selectors together. Update the
  [delivery order](README.md#delivery-order), [decisions](decisions.md) and
  [acceptance criteria](acceptance.md) when a confirmed change affects them.
  Keep proposed changes visibly separate.
- **People and roles.** Keep the [Codex role directory](../team-codex.md#role-directory)
  and [Watchdog responsibilities](../team.md#watchdog-intake-and-transfers)
  current. Preserve role names, team, responsibilities and who reviews or
  accepts work. Use role names in public records. Session IDs belong only
  in the local roster.
- **Work.** Each owner follows [same-turn issue updates](../team.md#same-turn-issue-updates).
  The overview and its supporting files must give a replacement owner the
  cause, change, reviewed inputs, results, exact next step and outstanding
  dependencies. For work without a finding, keep durable decisions and
  milestone results in their existing plan sections. Do not create a second
  issue list or a transcript per role.
- **Checkpoint.** At the [authorized Git handoff](../team.md#git-handoff),
  include these changes with their source and the verified index and archives.
  Compare the published commit with the intended local commit. Name any
  remaining local changes and missing evidence. An in-progress backup
  preserves the recorded state without advancing acceptance.

### Resume from the published revision

1. Open the WRECKSHOP checkout on `main`. Verify the repository, remote,
   revision and local edits using the [project guide](../../AGENTS.md#workspace).
   Read the [project skill](../../.agents/skills/wreckshop-workflow/SKILL.md)
   and the [setup instructions](../../README.md). Preserve existing work.
   An in-place recovery needs no extra checkout or full rebuild.
2. Read the last accepted milestone, decisions and remaining checks. Start
   at the first unproved requirement within the authorized stage. If evidence
   existed only on the lost computer, retain the historical result, mark
   the missing proof and repeat only the necessary checks under a new release.
3. Use the [issue register](../issues.md) to locate each open folder. Compare
   its state and next step with the actual files. Rebuild the index from the
   folders when it differs. The [public issue commands](../../tools/workflow/main/README.md#issue-records)
   work independently of the optional two-app transfer setup. Never invent
   a second operator or import an old assignment to satisfy a local check.
4. Match surviving chats by project, role and current identity. Exclude
   historical copies from dispatch even when visible in the sidebar. Apply
   [chat archive labels](../team.md#chat-archive-labels) when restoring a
   chat. Recover issue state from its folder even if the label is stale.
   When the user authorizes team restoration, recreate only missing roles,
   including Watchdog outside the worker pool. Keep paused roles paused.
   For each role, recover its assigned issues, review duties and first
   outstanding action from the versioned records. A new chat can resume the
   role without reproducing its private conversation.
5. Begin with an inactive [local queue](../team.md#local-records) if none
   exists. Record verified live identities locally. Reconcile owners,
   existing jobs, user limits and current inputs before assigning work.
   Old approvals, locks, timers and test releases do not restart jobs.
   A single authorized contributor can work from the same records.

Recovery is complete when every open item has an owner and next action,
the team can locate the relevant source and evidence, and the project
can distinguish verified work from work needing a fresh check. Missing
private state must never turn an unknown result into a pass.

### Base team and specialist chats

Use **16 base chats and at most 16 temporary specialists** across the
project. Name base chats `WRECKSHOP · <role>`. Offload independent work
to specialists by default under the [specialist lifecycle](../team.md#specialist-lifecycle).
Keep only the roles below as permanent chats. A base chat can be idle.

Follow [D-34](decisions.md) and the [chat archive labels](../team.md#chat-archive-labels)
when archiving, reopening an issue or returning a chat to service.
Keep the issue ID and task visible after the prefix. Default to `KEEP`.
Use `DEL` only to flag a chat for separate deletion review.
Keep permanent, rotating and historical chats separate using the
[Codex sidebar dividers](../team-codex.md#sidebar-dividers).

| Base role | Standing responsibility |
| --- | --- |
| MAIN | Scope, priorities, reservations, release and stage acceptance |
| Voice | User decisions, plan and rule edits, progress answers |
| Warden | Workflow quality, independent closure checks, index and authorized Git sync |
| Watchdog | Changed assignments, missed pickups, authorized transfers and stale pointers |
| Daybreak Lead | Decisions for the protected scope and its holds |
| Daybreak Startup | Startup, selection and connection checks |
| Daybreak Recovery | Worker lifecycle, interruption and cleanup |
| Daybreak Evidence | Session timing, observations and retained results |
| Engine | Shared runtime, world, physics and upstream integration |
| Gameplay | Server, networking, simulation, experiences and game rules |
| Client & Studio | Client, rendering, editor, Foundry and art integration |
| Creator SDK | Contracts, language bindings, runtimes and guest examples |
| Build & Tooling | Setup, dependencies, packaging, scheduling and build reproducibility |
| QA Infrastructure | Test design, discovery, runners, engine suites and regressions |
| QA Evidence | Independent result checks, performance measurements and coverage |
| QA Release | Release verification, live sessions and final checks |

Keep independent Startup, Recovery and Evidence work moving while Daybreak
Lead decides only the affected scope. QA Infrastructure can fix a runner
while QA Evidence checks previous results and QA Release prepares the next
eligible run. Keep verification independent of the author. Watchdog can
reconcile changed pointers while Warden reviews closures. Keep these
two roles separate.

When migrating the [Codex directory](../team-codex.md#role-directory),
match existing roles to these responsibilities before creating chats.
Retain live assignments, verify replacement pickup and retire redundant
chats as their work clears. Update the title lookup and role checks
together. Verify that each base role resolves once and no retired title
can receive new work. Restore this structure on a replacement computer.

## Short wakes

Send one keyword and, when needed, the shortest key that identifies the
assignment uniquely. Use its path and owner anchor when a shorter key is
ambiguous. Keep the instructions in the assigned file.

- **Read** takes or resumes the assignment by reading the named file.
- **Check** independently verifies the scope named in that file.
- **Run** checks the exact current MAIN release and executes only that command.
- **Sync** handles the authorized pointer or publication work.

A wake grants no new authority. Preserve active and transferred work,
existing holds and the original assignment. Avoid duplicate dispatch,
copied issue text and status pings. Verify pickup against the assignment
and inputs through [Watchdog intake and transfers](../team.md#watchdog-intake-and-transfers).
For an issue, point to its reserved phase in the [owning folder](../team.md#same-turn-issue-updates).
The worker records the outcome there before returning.
Follow [Warden's workflow audit](../team.md#workflow-audit) for issue and
closure records and the [invocation check](../team.md#invocation-check) for runs.

### Voice to MAIN

Send only a change that requires MAIN to act. Answer questions from current
records. Do not relay transcripts, discussion, repeated requests, progress
summaries or instructions MAIN already has. Voice edits confirmed rules
directly. A rule edit alone needs no message.

1. Combine related decisions into one short entry in the existing ignored
   `.data/team/Execution/Voice.md`. Give it a unique heading such as
   `V20270101-01`. Record only the changed outcome, scope, authority,
   exceptions, stop condition and relevant source pointers. Omit unchanged
   fields. Reference the preceding key for a correction. Keep issue facts
   in the issue folder and permanent decisions in the plan.
2. When cross-chat delivery is authorized, send one line, for example
   `Read Voice#V20270101-01`. Use the full path and heading only when
   needed to resolve the key. An urgent stop or narrower limit takes
   effect immediately. Send the restriction in plain words first without
   delaying it for a file update.
3. MAIN reads just the keyed entry and changed references, applies current
   holds and records the key in the existing queue or handoff. Voice
   verifies pickup there or from the resulting action. Never resend a
   consumed key, repeat a denied send or request a routine acknowledgement.
   If a key is missing or ambiguous, preserve existing limits and resolve
   the reference before acting. A key cannot restart paused work.

## First run and parallel work

1. **Stage 0, inventory.** N0 freezes [available inputs and products](audit.md#build-readiness).
   Record missing targets and compare installed contents only as products
   become available. Before adding workspace members, changing the loader
   or introducing fixtures, complete N0-REG. Migrate the layout
   checks, preserve all nine movement selectors and verify discovery
   against the [expected inventory](sdk-tests.md#define-the-expected-tests-first).
   Record current consumers and replacement cases under R0.
   Then make these two changes. Neither adds a check ID.
   - **Symbol prefix** ([D-15](decisions.md)). Shared starts from a passing
     N0-REG and moves every public symbol to `wreck_` in one change across the
     header, host, worker, guests and tests, before the 0B-REF Rust subset. It
     passes when all guests are rebuilt, no old
     alias remains, every worker fixture passes and the v2 records keep their
     bytes and meaning.
   - **Windows target** ([D-10](decisions.md)). Tooling & Builds starts from
     a passing N0-REG and switches to `x86_64-pc-windows-gnullvm`, removing
     GNU in the same change. It passes when the workspace build, the tests and
     one worker check succeed on that target and no GNU pin, setting or path
     remains. Fix what breaks. There is no fallback target.
2. **Stage 0, independent controls.** Engine proves [0A](runtime.md#before-the-first-session)
   in memory, without a loader, addon framework, SDK, database or renderer.
   Shared checks the Rust subset of 0B-REF over the unchanged v2 records. It covers all
   eight masks, bounds, rejection and recovery. Hidden-field replies, replay
   and stale generations wait for the stage 1 host validator. Addons &
   Experiences checks [CORE-00](acceptance.md#wreckshop-checks) separately.
   Loading movement, the menu and the camera belong to stage 1. Retain the
   Linux setup plan for launch qualification. Prepare the editor viewport
   and local package plans in parallel.
3. **Stage 1, Windows only.** Networking leads LIVE-01, the [movement session](runtime.md#first-playable-session).
   One headless authority at 60 Hz, one supervised server worker and two
   graphical clients must agree after contact, contention, faults and rejoin.
   Trace Rust requests from the host without changing v2. Report client
   guest execution separately. This is partial N2, R4 and PLAY-02. Complete
   the [stage 1 handoffs](#stage-1-handoffs) on Windows x64, including the
   headless server. Prepare the [three tooling backends](audit.md#build-readiness)
   together. Defer Linux x64 setup, CPU, worker, server, graphics and
   cross-platform runs to launch qualification under [D-25](decisions.md).
   Keep Apple silicon macOS runs for their own qualification.
   MAIN records [Stage 1 completion](acceptance.md#stage-1-completion) and
   pauses at the [stage boundary](../team.md#stage-boundaries).

   **Before Stage 2 features.** On explicit resume, Shared leads
   [SDK-FOUNDATION](sdk-tests.md#sdk-foundation). Use the accepted movement
   contract to build and exercise one editable starter in each of the nine
   languages. Addons & Experiences owns the examples. Testing & Validation
   independently checks creator edits and observed behavior. Run independent
   language cases in parallel on matching Windows inputs. MAIN records the
   [checkpoint verdict](acceptance.md#sdk-foundation) before releasing
   construction, viewport or other Stage 2 feature work.
   Retain the [Windows prerequisites for DuckDB and sherpa-onnx](audit.md#windows-target).
4. **Stage 2, construction trials.** After SDK-FOUNDATION, settle the [first public exchange](abi.md#first-public-exchange)
   and a versioned manifest schema, led by Shared, with the existing manifests
   migrated by Addons & Experiences. Complete each [Windows link check](libraries.md#windows-link-checks)
   before its library is used. Then prove the C++ tool, managed C#
   sensor and Luau alarm separately through Wasm. Use minimal public-SDK
   Sandbox and blank-mode fixtures. Check a local install, save,
   reopen, undo and lost connection. Begin speech, transfer and scale trials.
   These checks leave full construction and reuse open.

   In parallel with the Stage 2 SDK work, Rendering & UI runs
   [EDIT-01](editor.md#viewport-trial) on Windows using the pinned Bevy UI
   and Feathers. Verify [role separation](audit.md#role-builds), then measure
   the native viewport with its docked panels. Record focus, accessibility,
   image and timing results separately. Play through the standard loader
   follows the viewport trial. Exercise document and input logic on Windows.
   Retain the Linux and Apple silicon checks for their platform milestones.

## Stage 1 handoffs

Supply these before the LIVE-01 session. A missing handoff leaves it partial.

| Producer | Handoff and observable result |
| --- | --- |
| Engine | Split the client and server role builds. Supply the [live worker](runtime.md#live-worker-exchange) process with its deadline and restart. |
| Shared | Define the worker exchange messages. Daybreak reviews the exchange. |
| Server | Check the server dependency graph. Drive the authoritative tick. Supply session grants, revocation and the host reply validator for hidden-field replies, replay and stale generations, reviewed by Daybreak. Supply tick records and declare the supported load. |
| Tooling & Builds | Supply the [frame and tick recorder](diagnostics.md#frame-and-tick-recorder) and both role builds in the launcher. |
| Networking | Supply the Lightyear session and [input admission](runtime.md#input-admission), including clean leave and crash rejoin. |
| Client | Supply input, camera, menu and presentation. Supply frame and input records and declare the proposed minimum client profile and limits. |
| Addons & Experiences | Move from the blank experience to movement on the same binaries. |
| Testing & Validation | Verify seeded network simulator availability during Stage 1. Supply independent observations for both gameplay schedules. Use the simulator for full transport tests at R4. |

## Development candidates

For stage 3, prepare the following inputs before checking their consumers.
Record a manifest per role from the same source revision and content lock.
Identify the toolchain, SDK, templates, worker, product builds, project,
guest digests, settings and role-specific dependencies. A missing candidate
leaves the affected check partial.

| Producer | Handoff and observable result |
| --- | --- |
| Shared | Supply the versioned development SDK and reference vectors. Check the declared and invoked operations per language and role. |
| Tooling & Builds | Package the CLI, role binaries, worker, templates, launcher and independent standalone export. Run the same prebuilt guest without compilers on both clean installations. |
| Addons & Experiences | Supply the selected project, blank mode, saved gate and reuse fixtures. Compare the requested graph, effective settings and realm profiles with the loader’s actual session. |
| Rendering & UI | Run editor Play on a disposable snapshot through the standard loader, using the viewport path proven by EDIT-01. Stop and reopen with the authored revision unchanged. |
| Server | Supply the headless authority and checkpoint. Reopen the saved gate with matching ownership, pose and revision. |
| Networking | Connect two fresh clients. Compare each with the authority at matching confirmed ticks before and after reconnect. |
| Client | Show the gate to both players. Check input ownership and compare visible poses and one-shot cue counts with the authority. |
| Testing & Validation | Compare observations and guest identities across Play, dedicated sessions and both packaged paths. Reproduce the same refusal and recovery in each. |

N1 and 0B-REF supply the product and wire checks for N2. Run live guest
operations against the staged SDK in all nine languages. Review each binding with its [first-use checks](sdk-tests.md#creator-usability) as it lands. Require the staged cases at N2 and all installed starter cases at TOOL-01. Prove equivalent
reads, one accepted change and no effect on refusal. Close R1 on those live
owners, R2 on their service integrations and R3 on the import and export
round trip. Repeat R1 on the resulting packages. R4 adds full networking at
supported load. Prove PLAY-01 locally after PROFILE-01 and its other inputs.
Begin Workshop with a PROFILE-02 collection. After PLAY-01, R4 and STORE-01,
complete PLAY-02 then PLAY-03 on the matched candidates. Keep installed SDK
acceptance and genuine prior-minor comparisons at their later gates.

## Qualification order

Six rows are WRECKSHOP checks, separate from the 57 EGP IDs: CORE-00,
LIVE-01, EDIT-01, ISO-01, CORE-01 and FAIR-01. Their pass and fail conditions
are in the [register](acceptance.md#wreckshop-checks).

The [SDK-FOUNDATION checkpoint](acceptance.md#sdk-foundation) is an entry
condition on all Stage 2 work, including EDIT-01 and S0. It sits between
stages and leaves the numbered stages and qualification IDs unchanged.

Each entry names earlier **results** needed to close the check. Where a row
needs a provider, template or installed candidate, build that input first.
Creating a candidate and signing off its conformance are separate steps.
For example, TOOL-01 tests the installed candidate before R5 accepts it.
A stretch prerequisite requires a recorded verdict, including the reason
when unavailable. All applicable mandatory results must pass.

| Check | Outcome | Lead | Stage | Required results |
| --- | --- | --- | ---: | --- |
| [N0](acceptance.md#native-and-guest-foundation) | Available baseline and gaps | Tooling & Builds | 0 | — |
| [N0-REG](acceptance.md#native-and-guest-foundation) | Layout migration and expected test inventory | Testing & Validation | 0 | N0 |
| [R0](acceptance.md#native-and-guest-foundation) | Legacy consumers and fixture decisions | Testing & Validation | 0 | N0, N0-REG |
| [0A](acceptance.md#native-and-guest-foundation) | Isolated in-memory hierarchy | Engine | 0 | N0, N0-REG |
| [CORE-00](acceptance.md#wreckshop-checks) | Guest-free startup and exit | Addons & Experiences | 0 | N0, N0-REG |
| [LIVE-01](acceptance.md#wreckshop-checks) | First live movement session | Networking | 1 | 0A, CORE-00, recorded 0B-REF Rust subset |
| [EDIT-01](acceptance.md#wreckshop-checks) | Native Bevy viewport and Feathers trial | Rendering & UI | 2 | N0, N0-REG |
| [S0](acceptance.md#graphics) | Renderer and producer inventory | Rendering & UI | 2 | N0 |
| [N1](acceptance.md#native-and-guest-foundation) | Startup by product role | Tooling & Builds | 3 | N0, 0A |
| [0B-REF](acceptance.md#native-and-guest-foundation) | Wire and worker conformance | Shared | 3 | N0, N0-REG |
| [N2](acceptance.md#native-and-guest-foundation) | Live guest operations with staged SDK | Shared | 3 | N1, 0B-REF |
| [0B-LAB](acceptance.md#native-and-guest-foundation) | Matched language workload | Testing & Validation | 3 | 0B-REF, N2 |
| [0B-CS](acceptance.md#native-and-guest-foundation) | Managed guest conformance | Shared | 3 | N2 |
| [R1](acceptance.md#native-and-guest-foundation) | Feature ownership and lifecycle | Engine | 3 | N1, N2 |
| [R2](acceptance.md#native-and-guest-foundation) | Service integrations | Engine | 3 | R1 |
| [ISO-01](acceptance.md#wreckshop-checks) | Guest, asset and compiler worker containment | Engine | 3 | N2 |
| [R3](acceptance.md#native-and-guest-foundation) | Authoring and cook round trip | Rendering & UI | 3 | 0A, R1, R2, EDIT-01 |
| [R4](acceptance.md#native-and-guest-foundation) | Multiplayer correctness | Networking | 3 | N2, R3 |
| [PROFILE-01](acceptance.md#distribution-and-operations) | Local dependencies and removal | Addons & Experiences | 3 | R3 |
| [STORE-01](acceptance.md#gameplay-editor-and-services) | Offline durability and recovery | Server | 3 | R3 |
| [PLAY-01](acceptance.md#gameplay-editor-and-services) | Steam-free installation | Addons & Experiences | 3 | 0A, N2, R2, R3, PROFILE-01 |
| [PLAY-02](acceptance.md#gameplay-editor-and-services) | Shared construction and blank mode | Addons & Experiences | 3 | PLAY-01, R4, STORE-01 |
| [PLAY-03](acceptance.md#gameplay-editor-and-services) | Cross-game reuse and replacement | Addons & Experiences | 3 | PLAY-02 |
| [CORE-01](acceptance.md#wreckshop-checks) | Core independence and Wasm boundary | Addons & Experiences | 4 | PLAY-03 |
| [PROFILE-02](acceptance.md#distribution-and-operations) | Collection, cache and profile history | Addons & Experiences | 3 | PROFILE-01, PLAY-01 |
| [S1](acceptance.md#graphics) | WESL source and diagnostics | Rendering & UI | 3 | S0 |
| [N3](acceptance.md#native-and-guest-foundation) | World and correction regressions | Testing & Validation | 4 | R3, R4 |
| [S2](acceptance.md#graphics) | Graphics behavior | Rendering & UI | 4 | S0, S1 |
| [S3](acceptance.md#graphics) | Editor, baking and UI pipeline | Rendering & UI | 4 | S1, S2 |
| [S4](acceptance.md#graphics) | Six shader families across ten package forms | Rendering & UI | 4 | N2, S1, S2, S3 |
| [STORE-02](acceptance.md#gameplay-editor-and-services) | Concurrent transfers and construction saves | Server | 4 | STORE-01, PLAY-02 |
| [OPS-01](acceptance.md#distribution-and-operations) | Play routes, discovery and voice | Client | 4 | PLAY-01, R4 |
| [OPS-02](acceptance.md#distribution-and-operations) | Four listen-host policies | Networking | 4 | R4, STORE-01 |
| [STORE-03](acceptance.md#gameplay-editor-and-services) | Hosted data, analytics and recovery | Server | 4 | STORE-02, OPS-02 |
| [PROFILE-03](acceptance.md#distribution-and-operations) | Update policy and server assignment | Addons & Experiences | 4 | PROFILE-01, R4 |
| [OPS-03](acceptance.md#distribution-and-operations) | Functional Workshop and standalone delivery | Addons & Experiences | 4 | PLAY-01, PROFILE-02, ISO-01 |
| [COMPAT-01](acceptance.md#release-and-compatibility) | Versioned fixture migrations and rollback | Shared | 4 | R3 |
| [PLAY-04](acceptance.md#gameplay-editor-and-services) | Composition, conflict and rollback | Addons & Experiences | 4 | PLAY-01, PLAY-02, PLAY-03, STORE-01, COMPAT-01 |
| [PLAY-05](acceptance.md#gameplay-editor-and-services) | Launcher and standalone join, update and reconnect | Networking | 4 | PLAY-04, ISO-01, OPS-01, OPS-02, OPS-03, PROFILE-03, STORE-03 |
| [TOOL-01](acceptance.md#gameplay-editor-and-services) | Installed editor and CLI journey | Tooling & Builds | 5 | R3 |
| [TOOL-02](acceptance.md#gameplay-editor-and-services) | Wasm authoring tools and stock reopen | Rendering & UI | 5 | TOOL-01 |
| [TOOL-03](acceptance.md#gameplay-editor-and-services) | Git and project recovery | Tooling & Builds | 5 | TOOL-01 |
| [CREATOR-01](acceptance.md#gameplay-editor-and-services) | Installed SDK and examples for publication | Shared | 5 | N2, TOOL-01 |
| [CREATOR-02](acceptance.md#gameplay-editor-and-services) | Guest assertions and independent host results | Testing & Validation | 5 | CREATOR-01 |
| [UI-01](acceptance.md#gameplay-editor-and-services) | Accessible journeys and panels | Client | 5 | R3, S3 |
| [R5](acceptance.md#native-and-guest-foundation) | Shipped SDK and templates | Tooling & Builds | 5 | R3, R4, TOOL-01, TOOL-02, TOOL-03, CREATOR-01, CREATOR-02, UI-01 |
| [N4](acceptance.md#native-and-guest-foundation) | Installed native products | Tooling & Builds | 5 | N2, N3, R5 |
| [N5](acceptance.md#native-and-guest-foundation) | Removed legacy loading paths | Engine | 5 | N4, R5 |
| [R6](acceptance.md#native-and-guest-foundation) | Replacement and retirement evidence | Testing & Validation | 5 | R2, R3, R4, R5, N4, UI-01 |
| [S5](acceptance.md#graphics) | Final shader variants and caches | Rendering & UI | 5 | S0, S1, S2, S3, S4 |
| [S6](acceptance.md#graphics) | Renderer parity, shipped path and native output | Rendering & UI | 5 | S5 |
| [PLAY-06](acceptance.md#gameplay-editor-and-services) | Second-machine creator journey | Addons & Experiences | 5 | PLAY-05, CREATOR-01, CREATOR-02, TOOL-01, TOOL-02, TOOL-03, UI-01, N4, R5 |
| [SPEECH-01](acceptance.md#gameplay-editor-and-services) | Offline speech packs and both directions | Client | 5 | N2, PLAY-02, PLAY-03, PLAY-04, PLAY-05, PLAY-06 |
| [FAIR-01](acceptance.md#wreckshop-checks) | Fair-play verdicts | Server | 5 | R4, ISO-01, OPS-01 |
| [PERF-01](acceptance.md#performance-method) | Full yard workload record | Server | 5 | R4 |
| [PERF-02](acceptance.md#performance-method) | Server timing verdict | Server | 5 | PERF-01 |
| [PERF-03](acceptance.md#performance-method) | Normal client frame verdict | Client | 5 | S5, S6, UI-01 |
| [PERF-04](acceptance.md#performance-method) | Crowded client frame verdict | Client | 5 | PERF-01, S6 |
| [PERF-05](acceptance.md#performance-method) | Core scaling and cache experiments | Testing & Validation | 5 | PERF-01, PROFILE-02 |
| [REL-01](acceptance.md#release-and-compatibility) | Final installers and packaged retests | Tooling & Builds | 5 | N4, N5, R5, R6, S6, OPS-03, PLAY-05 |
| [REL-02](acceptance.md#release-and-compatibility) | Side-by-side installs, help and recovery | Tooling & Builds | 5 | TOOL-01, REL-01, UI-01 |
| [LAUNCH-01](acceptance.md#release-and-compatibility) | Full launch decision | MAIN | 5 | All preceding checks |
| [V1-01](acceptance.md#release-and-compatibility) | Stable contract decision | MAIN | 6 | LAUNCH-01, COMPAT-01 |

## Handoffs that span stages

- **Security boundaries.** Engine builds ISO-01 and Server builds FAIR-01.
  Daybreak designs and reviews both. Daybreak records the FAIR-01 protected
  properties before the stage 3 candidates. Admit no third-party content
  before ISO-01 passes. Host nothing outside development before the
  [network protections](runtime.md#network-and-authority) are checked.
- **Hosted services.** Server leads the directory, issue records, dashboards,
  presence, friend data, privacy handling and [dedicated server operation](packages.md#dedicated-server-operation).
  Client leads their in-game surfaces. Networking leads any relay or
  traversal, including the WRECKSHOP relay and the provider interface for
  1.0 ([D-03](decisions.md)). Zachary operates the public services
  ([D-04](decisions.md)).
- **Creator conformance.** As each provider lands, exercise [public operations](creator-api.md)
  with [executable test addons](sdk-tests.md#two-independent-verdicts) and
  independent Bevy observations. Prove removal and restoration. Repeat on
  installed candidates under TOOL-01, CREATOR-01 and CREATOR-02. Require
  each applicable operation, language and context. Separately record all
  99 pairs of languages and exercises, mixed composition and an
  [independently authored game](creator-api.md#proving-a-complete-game).
  TOOL-02 tests [personal and bundled Wasm helpers](sdk-tests.md#wasm-authoring-tools).
  Reopen, edit, cook and export on a stock installation without them.
  Trace the loaded graph and a refused request in [the editor and the CLI](diagnostics.md#acceptance).
  Check guest spans and counters in all nine languages as the diagnostic
  operations become available. R5 checks the packaged SDK against these
  results. Repeat R1 on shipped artifacts. PLAY-06 repeats the creator
  journey on a second machine.
- **Local and hosted state.** Repeat stage 3 construction checkpoints under
  the declared supported load in STORE-02 before STORE-03. Preserve populated
  fixtures from the first versioned format. COMPAT-01 requires real migration
  and rollback cases before PLAY-04. As soon as a genuine prior minor exists,
  add its unchanged binaries and saves. Keep unavailable history explicit.
  A rebuilt example cannot prove compatibility with a prior binary.
- **Distribution.** Close functional OPS-03 after PROFILE-02 and before
  PLAY-05. Test [restart and recovery](packages.md#updates-and-join) via the
  launcher and standalone supervisor. Check failed preview reload separately.
  After S3–S5 repeat packaged OPS-03 then PLAY-05 with rollback for REL-01.
  Verify final contents and dependencies under N4 and REL-01.
- **Graphics.** Test [six WESL families](editor.md#shader-assets), each as
  an asset-only pack and with each of nine languages. Require 60 base
  cases per graphical target before variants. Close S6 on the shipped
  renderer, visual parity and native output dimensions. Then measure
  PERF-03 and PERF-04 on those artifacts.
- **Performance.** From the first network build report [three verdicts](acceptance.md#performance-method)
  at each milestone. Keep the 128-builder server trial and native 1440p
  at 144 Hz for normal and yard clients independent. Report every miss,
  invalid run or unavailable workload. PERF-02 and PERF-04 can pass only
  with a valid PERF-01 workload. Require 60 Hz at supported load, minimum
  client responsiveness and applicable PERF-05 measurements, including
  capture overhead, even when the full yard is unavailable.
- **Launch and later products.** LAUNCH-01 includes the [release decisions](acceptance.md#release-decisions),
  fair play, core independence and negative controls. Missing mandatory
  results block the affected release. Repeat applicable checks on Apple
  silicon and the [mobile client matrix](acceptance.md#mobile-client-parity)
  for their own releases. V1-01 separately qualifies the oldest promised
  inputs and last supported pre-1.0 binaries. Repeat affected compatibility,
  migration and recovery cases for every later same-major candidate.

## Evidence and recovery

When the order changes, compare the table with the acceptance register.
Require one row per check, a named lead from the team roster and a stage
within the check's development window. Each prerequisite must appear earlier
in the table and close by that stage. The one exception is a named partial
result, such as LIVE-01's 0B-REF Rust subset, which counts only for what it
records. Expand the launch row to include every
preceding check. Trace back from V1-01 and reject cycles or unreachable rows.
Check for implicit dependencies in the instructions as well. In a disposable
fixture, repeating a complete qualification row unchanged must fail the
one-row rule even when the ID, lead and stage still match the inventory.
Check a missing row and a changed lead independently.

For each result record the check, target, role, exact inputs, expected
behavior, command, observed result and recovery point under the
[evidence rules](acceptance.md#evidence-rules). Compare expected, selected,
executed and passing cases. Preserve failures and exclusions. On a changed
dependency or failed case, identify affected consumers and invalidate their
stale results. Correct all known defects and queue affected cases for the next
MAIN-released batch against the corrected inputs. Continue independent work only within
its authorized scope. A plan entry never grants approval to publish.

### Publishing daily issue archives

Follow the [team issue-record procedure](../team.md#issue-records) for
closure, reopening and the [derived issue register](../issues.md). Keep the
readable canonical issue folder. After independent verification supports
closure, record the verified date in **Closed UTC** and use that date for
**Archive UTC**. For historical closures whose date cannot be proved, record
**Closed UTC** as Unknown and use the actual first archive admission date
in UTC. Keep prior archived dates in **Earlier archives** when applicable.
An open issue's current files are ineligible for archiving.

Publish one ZIP per UTC day at `markdowns/issues/archive/YYYY-MM-DD.zip`.
Include only the four public Markdown files from each eligible closed
folder, with their bytes unchanged. Include eligible script changes and
diff excerpts as text in `repair.md`. Leave raw evidence, binaries,
generated files and private records in their existing locations. Preserve
completed days and earlier archived copies on reopen. The archive for the
current UTC day can accumulate closures and must be marked provisional in
the register. Repeating the same admission leaves one snapshot per issue
for that day.

For authorized publication, follow the [team publication procedure](../team.md#publish-issue-archives).
From the verified main checkout, use the same released CLI SHA-256 for
each offline command, replacing `<released-digest>` with the full digest.

```text
xmake ws -P tools/workflow/main --offline --cli-sha256=<released-digest> codex archive-issues
xmake ws -P tools/workflow/main --offline --cli-sha256=<released-digest> codex generate-issue-index
xmake ws -P tools/workflow/main --offline --cli-sha256=<released-digest> codex check-issues
xmake ws -P tools/workflow/main --offline --cli-sha256=<released-digest> codex check-issue-archives
```

Run in that order. After archive creation succeeds, capture generator
stdout byte-for-byte in a fresh temporary file with stderr
separate. After a zero exit and review, Warden replaces the derived index
with those exact bytes under the writer release. Preserve the prior index
and diagnostics if generation fails. Run `check-issues` against the saved
index, then run `check-issue-archives`. Publish only after all four commands
succeed and the Git handoff authorizes publication.
