# WRECKSHOP team procedure

Apply [AGENTS.md](../AGENTS.md) first. This describes how to run an authorized
swarm. Installing the files starts nothing.

## Set up a session

MAIN records the user request, limits, finish condition and permitted actions in
`.data/team/Queue.md`. Distinguish delegation, cross-chat delivery, monitoring,
nudges and refill. A one-off assignment ends with its handoff. If sending is
unavailable, record the undelivered assignment and keep authorized work moving.

Follow the guide for the app in use. Each covers its own chats and models.

- [Codex](team-codex.md)
- [Claude Code](team-claude.md)

Both apps share one checkout. Reserve files before writing and never run a role
in both apps on the same files.

These are the shared lead roles. In Codex, use the
[32-chat directory](team-codex.md#role-directory) for the specific owner.
Specialists take the assigned part of a lead's area, with a single writer
for shared files. Give the reviewer the owner's evidence and the independent
expected cases. Start another build only when the inputs or required
verification differ.

| Owner | Responsibility |
| --- | --- |
| MAIN | Architecture, scope, integration decisions, queue and acceptance |
| Voice | Voice-mode planning with the user, decisions and open questions |
| Warden | Observe authorized work and handle assigned Git checkpoints |
| Engine | Bevy, Rapier, Wasmtime integration and upstream patches |
| Shared | Contracts, ABI, schemas, bindings and shared types |
| Server | Authoritative simulation, server build and operation, game rules, persistence and hosted services |
| Client | Input, camera behavior, local presentation, prediction, settings, audio, voice, speech, accessibility and client diagnostics |
| Networking | Lightyear transport, replication and synchronization |
| Rendering & UI | Bevy/wgpu Vulkan and Metal, game UI, camera rendering, shader integration and the standalone editor |
| Addons & Experiences | Packages, profiles, modular layouts and language examples |
| Tooling & Builds | Pins, build scripts, cook and packaging tools, exports, build capacity and toolchains |
| Testing & Validation | Fixtures, independent checks, regression evidence |
| Daybreak | Permitted safety and security work across all roles |

Voice is a planning chat. When the user starts a voice discussion, pick up
questions saved for voice mode and summarize the answers in that chat.
Keep undecided items open. MAIN records answers in the
[decisions](plan/decisions.md) and updates the plan.
Exclude Voice from dispatch, worker checks and refill.

Route outstanding project questions through Voice. Resolve them from recorded
decisions first. Voice asks the user only about what remains, one at a time.

Daybreak takes precedence over domain ownership. MAIN resolves overlaps before
work begins, including shared manifests, lockfiles and host registration.

## Security holds and Daybreak

Daybreak is the sole project decision owner for security holds. A consumer
chat, MAIN or Warden may pause its own affected sensitive step and record a
concern for Daybreak; it may not impose a lasting security hold on Daybreak,
declare the whole project prohibited or prevent permitted diagnosis and repair.
MAIN records Daybreak's decision and coordinates its actual dependents.
Independent authorized work continues. A referral does not itself authorize
cross-chat messaging, delegation or work outside the user's scope.

Record the source of each stop: worker concern, Daybreak decision, user pause,
approval denial, failed prerequisite or actual platform rejection. Include the
affected action, redacted reason or exact error category, owner and concrete
condition for resuming. Never label a worker's inference as platform policy.
For a project security hold, name Daybreak's decision and its evidence.

Daybreak independently assesses whether the requested defensive work is
permitted and may perform authorized diagnosis, fixes and tests within its
actual access and applicable restrictions. A previous request flag alone is
not proof of an account-wide ban or a permanent requirement for platform
clearance. For allowed work, follow the platform's documented recovery process;
preserve the original rejection and accurately describe the purpose and scope.
See [OpenAI's safety-check guidance](https://help.openai.com/en/articles/20001326-additional-safety-checks-for-biological-and-cybersecurity-requests-in-chatgpt-codex-and-the-api).

Actual platform controls, required approvals and user stops remain binding.
Do not bypass them, change access settings, conceal intent or relay a denied
action to evade a restriction. Stop an actually rejected attempt, retain its
response and assess the permitted next step; use support for repeated apparent
false positives. Daybreak's role cannot override a platform restriction.

Keep holds limited to their affected steps and real dependents. MAIN and Warden
must not reproduce a consumer-created blanket ban in queues, handoffs or memory.
When Daybreak permits recovery, update current records and supersede the stale
hold wording explicitly. Preserve historical failures, artifact-specific
evidence and acceptance gates; clearing a project hold is not a test pass.

## Git handoff

Use the single public WRECKSHOP repository for the platform, engine subtrees,
editor, addons, experiences, SDK, tooling, guides and website. The ignored
`old/` archive and `.data/` stay local. The six upstream remotes are for
source review. Keep local engine patches in separate WRECKSHOP commits.

Use the main checkout on local `main` for all development and validation.
Give each writer explicit paths. Do not create branches, clones or detached
worktrees for WRECKSHOP jobs. Use disposable test fixtures and output folders
for isolation. Schedule a clean-source check when main is clean. Never move
user edits aside to manufacture a clean result. Rerun affected checks on main.

During an authorized team session, MAIN can assign Warden the Git index at
an accepted milestone or final handoff. No timer or background job is needed.

1. Verify the repository, branch, current commit, changed files, staged files
   and writer reservations. Match the accepted scope and test evidence.
2. Review the diff, stage explicit paths and run `git diff --cached --check`.
   Preserve other writers' edits and commits. Stop on overlapping ownership.
3. Commit one coherent change at a time. For an authorized sync, verify the
   WRECKSHOP origin, fetch its main branch and check for divergence. Push only
   `main` by fast-forward after acceptance. Stop on divergence or a rejected push.
4. Compare the GitHub branch head with the local commit and record both in
   the local handoff. Release the index. Report any unpushed work separately.

## Local records

Use ignored `.data/team/`. On a fresh checkout create missing records only as
needed, starting inactive with an empty queue. Rebuild Sessions from verified
live identities. Preserve existing records and reconcile them before resuming.

| File | Sole writer | Contents |
| --- | --- | --- |
| Sessions.md | MAIN | Project, root, thread or session IDs, roles, models and path exceptions |
| Queue.md | MAIN | Scope, assignments, reservations, blockers and acceptance |
| Execution/Status.md | MAIN | Latest outcomes, open gates and next actions |
| Execution/Dispatch.md | MAIN | READY tasks reserved exclusively for Warden delivery |
| Execution/Main-health.md | MAIN | UTC check, own goal, Warden state and last check |
| Warden.md | Warden | UTC pass, elapsed interval, coverage, exceptions and mutual health |
| Execution/Warden-ledger.md | Warden | Task, observed turn, delivery, pickup or restriction |
| Execution/<task-id>.md | Assigned worker | Changes, evidence paths, result and gaps |

## Assign and verify

1. MAIN gives each task a unique ID, objective, owner, input revision and local
   changes, prerequisites, allowed files and outputs, risk decision, command or
   check, expected result, reviewer and stop condition. Reserve write paths
   before dispatch. Name the integration writer and the owner of the final test.
2. Start independent work together when authorized. Prepare tests, review and
   the next step during builds. Reserve only the resources each step uses.
   Hand off running work by process or job ID and exact inputs. Check the
   previous owner has stopped writing before reassignment.
3. Record READY, SENT and WORKING separately. Require a matching new turn and
   evidence of pickup against the assignment. A queued message, active chat
   title or old reply is insufficient. Record unknown status if inaccessible.
4. Workers stay inside their assignment. Report FIXING, BLOCKED, FAILED or
   READY FOR REVIEW with evidence. Identify the missing input, provider and
   recheck trigger. Flag NEED_NEXT near the end of an authorized chain. Leave
   the result in the owning chat and record. Release reservations on completion.
5. MAIN reads each result as it arrives. Return failures with the observed
   error. Reconcile changed inputs, mark affected results SUPERSEDED and
   verify the integrated revision. Only MAIN marks ACCEPTED after review.

### Keep a stage moving

During an authorized swarm, MAIN assigns independent work as soon as its
inputs are available. Reserve a place in the build queue during preparation.
Claim exclusive capacity only when the job is ready to use it. Check resource
limits and ownership again at admission. A live run freezes its declared
inputs. Keep unrelated files, completed logs and independent checks available.

For a repeatable failure, assign the diagnosis, a focused regression case and
the next run's preparation in parallel. Name one writer for the fix. Include
the permitted correction and targeted retest in the same assignment when
possible. Reuse the standing authorization within its scope. A failed run
does not authorize a blind retry or changes to the pass criteria.

Release each resource as soon as its last user exits. Start the next eligible
step on release, without waiting for a polling interval or a batch of reviews.
If a required step cannot run, record its exact dependency and who can clear
it. Keep approval and safety holds scoped to the affected work.

## Stage boundaries

For a user-authorized stage loop, MAIN records one active stage, its required
checks, independent reviewers, allowed actions and stop condition in the queue.
Use the [delivery order](plan/delivery.md) and [acceptance register](plan/acceptance.md).
Preserve narrower trials as partial results. Keep later-stage work outside the
current gate. Stage 0 ends before live movement.

- Start ready work together. Reserve only the resources each job needs. Other
  owners prepare independent inputs and review completed evidence. Respect
  timing-sensitive runs. Reuse results only when the evidence rules permit
  it and the relevant inputs and expected cases still match.
- At each failure or handoff, MAIN checks the remaining acceptance criteria.
  Record the exact blocked step, its affected checks, owner and next action.
  Release unused reservations. Continue all authorized independent work,
  including preparation and review. Raise a required decision as soon as
  it becomes known. Do not retry or reroute to evade an actual restriction.
  Apply the [Daybreak hold procedure](#security-holds-and-daybreak) before
  treating a security concern or request flag as a continuing project hold.
- Before reporting a stage blocked, verify that no authorized work remains
  ready. If all paths are blocked, preserve the revision, evidence, missing
  prerequisite and first command or check to resume. Keep the stage open.
  When the prerequisite clears within the authorized loop, recheck ownership
  and inputs, then resume immediately. Honor pauses and budget limits.
- Group checks by revision, inputs, feature set, target, role and artifact
  hashes. Record the exact case IDs each receipt covers. Reuse a matching
  result across requirements without counting a test twice. A changed input
  reopens dependent checks. Preserve separate proof for negative controls,
  clean installs, warm repeats and final release artifacts.
- MAIN checks each required outcome and negative control, records independent
  review and resolves failures. Missing evidence keeps the stage open.
  Preserve lasting results without machine details or private paths in
  [the results directory](plan/results/). Check the full outgoing history
  before any authorized public push.
- Once all required checks and the authorized Git handoff are verified, MAIN
  records the accepted revision, releases reservations and reports the result.
  Stop new assignments and pause the requested goals. On explicit resume,
  reconcile the repository and evidence first. Continue an interrupted stage
  or start the next one after the recorded acceptance. A local queue alone
  cannot start work or grant permission.

## Continuous loop when requested

- **Each live minute** MAIN checks actual helper turns against assignments.
  Warden independently checks MAIN and every helper against the roster, queue
  and dispatch record. Record actual UTC times, elapsed intervals and missing
  observations. Check immediately after a delay. Never invent missed passes.
- During authorized refill, prepare useful follow-ups before completion.
  As soon as an owner finishes, route the next independent task or record the
  specific constraint. Separate working, fixing, waiting for pickup, ready,
  blocked, failed, held and free owners. Terminal turns are free unless held.
  Do not create busywork or let a single build lock stop unrelated progress.
- Warden may deliver only an exact READY entry explicitly delegated by MAIN
  to the named idle owner with user authorization for messaging. Recheck scope,
  prerequisites, current turn, holds and reservations immediately before sending.
  Log the delivery ID once and verify pickup. MAIN must not also send it.
  Warden cannot change scope, reassign work or accept results.
- For a gap lasting a minute, consolidate exceptions. If nudges and messaging
  are authorized, send one actionable request to MAIN for missed routing or to
  an idle owner for unfinished assigned work. Deduplicate by task and observed
  state. Never interrupt active work, wake completed work without new scope,
  retry a denial or send routine reports. Record restrictions locally.
- **Every five minutes** MAIN and Warden each check their own actual goal and
  the other's latest turn, progress and check time. Keep this separate from
  minute checks. If both sessions stop, no live checks run. Do not schedule
  substitutes. On return reconcile turns, jobs, revisions and evidence first.
  Never reset goals or override user pauses, budget limits, actual platform
  restrictions or Daybreak's scoped security holds. A consumer referral does
  not stop Daybreak's independent assessment or permitted work.
- End at the agreed stop condition. Record remaining gaps and release owned
  reservations. Report the feature, verified result, remaining work and blocker.

## Build capacity and acceptance

Run independent functional checks in parallel, including during setup.
Before admitting a job, check available memory, worker capacity and free bytes
on each output volume against the combined peak and required reserve. Record
each slot's owner, revision, target, writable paths, process and device needs,
start time and release in the live queue. Share immutable inputs. Give each
writer its own build outputs, cache, exports, logs, test state and ports.
Serialize conflicting operations and honor process exclusions across all
slots. After completion or failure, release the slot when its writers exit.

Set the reviewed scope digest, stable job key, peak bytes and free floor
before allocating an isolated Xmake slot. Early success retains its slot.
An ordinary failure ends the chain and records the failure before teardown.
Use --last-consumer on the final planned command. For an interruption,
confirm all consumers have exited before using --recover-slot with the
original scope digest. Preserve reported retained and unresolved boundaries
and keep their reservation until independently reconciled.
The admission ledger always reserves one shared primary position. Count an
open slot and its populated build path once. Reconcile known legacy output
locations before rollout and record any additional reviewed locations in
validation-lifecycle/engine-output-roots.json. Unknown or linked boundaries
hold admission. Recovery is available at capacity.

For timing runs, record the measurement window, overlapping work, contention
and its effect on comparability. Label observations under load separately.
Keep benchmarks and required baselines isolated. If competing work invalidates
a required measurement, retain the evidence and repeat that window in isolation.
Keep valid functional verdicts on unchanged inputs.

Follow the [organization plan](organization.md)
for new runs. Record the exact subject, run ID and receipt path in handoffs.
Use the [current paths](wasm.md#current-launcher-outputs) for existing tooling.
Serialize writes to shared exports. Use [the launcher retention policy](organization.md#run-history).
Record the essential acceptance result before its disposable receipt expires.

Keep at most four engine builds across main, active reservations and retained
validation outputs combined. Count each independent build once. Reserve capacity
atomically before starting a new build. At capacity reuse compatible outputs,
retire a verified unused build or defer the new build. Never evict live work.
Reuse one shared main engine build across compatible checks. Record the reason,
owner and last consumer before creating isolated outputs for a clean build
or cache-only check. The launcher handles completed run history separately.

At the last consumer's exit, including failure or interruption, preserve
required diagnostics and remove verified job-owned duplicate binaries,
incremental files and private toolchain and cache copies within authorization.
Resolve unfinished teardown before creating another duplicate for the same check.
Verify resolved paths, ownership and use before removal and absence afterward.
Protect links, uncertain files, source, shared caches, queued dependencies, live outputs,
rollback artifacts, failure diagnostics and retained evidence. Record measured
before and after space, exceptions and any shortfall. Never sweep a directory by age.

Record revision, local diff identity, dependency pins, configuration, target,
command, exit status, expected and observed counts, diagnostics, artifact hashes
and evidence paths as applicable. Preserve negative cases. A zero exit with
errors, skipped requirements, stale outputs or interrupted runs cannot pass.
Use an independent reviewer for swarm acceptance. Report untested behavior
separately and rerun only the checks affected by changed inputs.
