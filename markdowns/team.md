# WRECKSHOP team procedure

Apply [AGENTS.md](../AGENTS.md) first. This describes how to run an authorized
swarm. Installing the files starts nothing. The [repair batch rule](#repair-batch-rule)
governs every test start, including examples, released handoffs and retries.
Use the [project skill](../.agents/skills/wreckshop-workflow/SKILL.md) to find technical guidance.

## Set up a session

MAIN records the user request, limits, finish condition and permitted actions in
`.data/team/Queue.md`. Distinguish delegation, cross-chat delivery, monitoring,
nudges and refill. A one-off assignment ends after the [owner's update](#same-turn-issue-updates)
and the requested result. If sending is unavailable, record the undelivered
assignment and keep authorized work moving.
Use [Short wakes](plan/delivery.md#short-wakes) for authorized direct-chat
and cross-chat delivery. Keep work scope and instructions in the assigned
file, including assignments without an issue ID.

Follow the guide for the app in use. Each covers its own chats and models.

- [Codex](team-codex.md)
- [Claude Code](team-claude.md)

Both apps share one checkout. Reserve files before writing and never run a role
in both apps on the same files.

These are the shared lead roles. In Codex, use the
[role directory](team-codex.md#role-directory) for the specific owner.
Specialists take the assigned part of a lead's area, with a single writer
for shared files. Give the reviewer the owner's evidence and the independent
expected cases. Start another build only when the inputs or required
verification differ.

| Owner | Responsibility |
| --- | --- |
| MAIN | Architecture, scope, integration decisions, queue and acceptance |
| Voice | Write confirmed planning and rule changes directly in the project, resolve open questions with the user |
| Warden | Check MAIN, audit and repair authorized workflows, handle assigned Git checkpoints |
| Watchdog | Track changed operational intake, exact pickups and preauthorized transfers for MAIN |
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

Voice handles planning outside dispatch, worker checks and refill. Check
[recorded decisions](plan/decisions.md) and later user directions before
reopening any saved question, including in `Execution/voice-questions.md`.
Keep issue-specific decisions and open questions in the owning issue folder.
Voice writes confirmed changes to the relevant versioned plan or rule in
the same turn, checks the affected references and records its own issue work.
Keep proposals separate from decisions. MAIN coordinates implementation
and acceptance. A chat message or private memory cannot change a project rule.
Follow [Voice to MAIN](plan/delivery.md#voice-to-main) for changes that
require coordination. Keep routine conversation out of MAIN's context.

Daybreak takes precedence for sensitive work only. MAIN resolves overlaps before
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
2. Apply [Publish issue archives](#publish-issue-archives) for issue publication.
   Review the diff, stage explicit paths and run `git diff --cached --check`.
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
When machine or chat history is unavailable, [recover from the published
revision](plan/delivery.md#recover-on-another-pc). Public issue work needs
no prior roster, private queue or paired session.

| File | Sole writer | Contents |
| --- | --- | --- |
| Sessions.md | MAIN | Project, root, thread or session IDs, roles, models and path exceptions |
| Execution/Voice.md | Voice | Keyed user decision changes and operational references for MAIN |
| Queue.md | MAIN | Scope, assignment and issue locators, reservations, release conditions and acceptance decisions |
| Execution/Status.md | MAIN | Operational stage gates and links to authoritative receipts and issue folders |
| Execution/Dispatch.md | MAIN | READY tasks reserved exclusively for Warden delivery |
| Execution/Watchdog.md | Watchdog | Changed assignment and issue pointers, revisions, pickup and preauthorized transfer receipts, plus actual wake times |
| Execution/Main-health.md | MAIN | UTC check, own goal, Warden state and last check |
| Warden.md | Warden | UTC pass, elapsed interval, coverage, exceptions, workflow reservations and release, mutual health |
| Execution/Warden-ledger.md | Warden | Preserve historical entries. New entries carry operational task and issue locators, delivery, pickup and release only |
| Assigned path under `Execution/`, e.g. `Execution/S1/S1-<id>.md` | Assigned worker | Operational pickup, release and references to original evidence and issue folders |

## Assign and verify

1. MAIN coordinates product assignments. Warden coordinates workflow repairs
   within the [authorized audit](#workflow-audit) and MAIN's reservations.
   In the assigned file the coordinating owner gives each task a unique ID,
   objective, owner, input
   revision and local changes, prerequisites, allowed files and outputs,
   risk decision, command or
   check, expected result, reviewer and stop condition. Reserve write paths
   before dispatch. Each specialist integrates its reserved paths under
   [integration ownership](#integration-ownership). Name the final test owner.
   Give shared declarations one writer. Review producers, consumers and
   registration together against the integrated source.
2. Start independent work together when authorized. Prepare tests, review and
   the next step during builds. Reserve only the resources each step uses.
   Hand off running work by process or job ID and exact inputs. Agree on a
   [release record](#release-and-pickup) before the producer starts.
3. Record READY, SENT and WORKING separately. Require a matching new turn and
   evidence of pickup against the assignment. A queued message, active chat
   title or old reply is insufficient. Record unknown status if inaccessible.
4. Workers stay inside their assignment. Apply [same-turn issue updates](#same-turn-issue-updates)
   on discovery, repair, review and verification. Flag NEED_NEXT near the
   end of an authorized chain.
   Release completed writer reservations. Keep inputs and artifacts reserved
   for remaining consumers.
5. The coordinating owner checks new or changed assigned results and verifies
   pickup and evidence. Record the observed error for each failure. Reconcile changed inputs,
   mark affected results SUPERSEDED and verify the integrated revision.
   Warden records workflow verification and release; MAIN alone accepts product
   results and stages. Reuse the same handoff instead of requesting a second report.

### Coordinator-only execution

In a swarm MAIN plans, reserves paths, decides cross-component conflicts,
dispatches, checks evidence and releases or withdraws batches. MAIN can
read status, maintain coordination records and run the scheduling helper.
Only a direct user assignment to MAIN grants an exception for specific
execution work. A general request to proceed or release testing grants none.

Before releasing each command, record its specialist operator, independent
reviewer, input revision, outputs and stop condition in the existing queue.
Build & Tooling owns setup, packaging and builds. The assigned QA or
domain specialist runs validation and live
sessions. Name a qualified alternate if needed. The operator confirms pickup,
checks admission, runs and supervises the job and returns the original receipt.
The responsible specialist integrates repairs through verification.
MAIN reconciles results and routes the next step. A missing operator or
unconfirmed pickup leaves that command unstarted. Reassign it without
self-execution. Preserve an in-flight job under its existing supervisor to
terminal receipt. Never duplicate or restart it to change ownership.

### Keep a stage moving

For each [repair batch](#repair-batch-rule), use [backlog coverage](#backlog-coverage)
to schedule the full register. Start independent edits and source review
together. A live run freezes only its declared inputs through final release.
Use [review readiness](#review-readiness) to avoid waiting turns. Release
each resource after its last consumer. Follow the [repair clock](#two-minute-repair-loop)
without treating a deadline as permission to test.

### Release and pickup

For each contested output, record one next writer and the next consumer
in order. Before the producer finishes, record the next writer and exact
release condition. Confirm pickup when executable work starts. Prepare
independent inputs in parallel under [review readiness](#review-readiness). If the
writer cannot start, the dispatcher records the reason and passes that
output to the consumer. A dormant assignment holds no resources.

Use the current attempt's identity in every handoff. Once the named
writer is checking the released inputs, its successor must see that
attempt's release or explicit decline before freezing those same files.
An earlier decline, unchanged file hashes or no visible compiler process
cannot settle an active handoff. If the writer is interrupted, reconcile
the actual processes, files, partial results and authorization before
reassigning. Do not reserve unrelated paths or wait for routine polling.

For example, when a launcher fix precedes packaging, the launcher owner
records pickup before the final preflight. Packaging can prepare its
manifest immediately. It captures the source after the writer releases
the new files or explicitly yields the current attempt. Verify the exact
hashes again at capture. If an earlier capture is already active, preserve
it until the last consumer releases it.

Use the producer's authoritative job record for the assigned attempt.
Check the job identity, output, terminal state, explicit release, last
consumer and current writers. A released output may be reused after a
failure. A dependent test still needs its own prerequisites. Check the
matching receipt, exit status, expected cases, input pins and required
reviews before relying on a result. Missing or contradictory evidence
blocks only the dependent action.

Before the producer finishes, MAIN links the job record, owner handoff
and expected result for this attempt. MAIN alone compares
the records with the last observation using
[`api.pin`](../tools/pipeline/domains/scheduling/queue_handoff.lua) on their full text.
Read the current records on first use or resume. A changed record triggers
immediate review even if the queue is unchanged. Never filter a handoff
by a keyword, heading or sentence pattern. A change alone grants no
permission to run. Check the terminal result and writer release separately.

On verified release, start eligible source work under existing authority.
A test still requires the [batch release](#repair-batch-rule). Never wait for a final chat reply or the next Warden pass.
Report and review can finish in parallel. Record the release, pickup,
command start and verified verdict separately.

### Two-minute repair loop

The operating target is 120 seconds from the first observed failure to a
focused verdict on the integrated correction. Use the original observation
from the failing command or owner. Include detection, dispatch, diagnosis,
waits, edits, rebuild and verification. Never restart the clock on reassignment,
another attempt, a changed issue ID, compaction or a new session.

1. Preserve the failure and correct the cause in the owning source. Use
   existing evidence to isolate setup, workload and cleanup. Queue the
   smallest decisive positive and negative cases in the combined batch.
   Preserve the original product path for live proof. Repair a recurring
   setup problem once in the shared helper.
2. Recheck the affected inputs and [release evidence](#release-and-pickup).
   Resolve actual dependencies. A released writer, free device or approval
   does not clear a project hold. Prepare changes without occupying resources.
3. MAIN reconciles producer changes in its existing loop. The passive
   [handoff helper](../tools/pipeline/domains/scheduling/) compares both
   queue sections and prerequisite evidence. It cannot assign, approve,
   launch or release work. Record changes once.

4. Record first failure, integration, focused verdict and any timing
   correction in the [issue folder](#issue-records), with the original UTC
   timestamps, owner, affected inputs and evidence references.
   Keep explicit offsets and fractional seconds when reading timestamps.
   Normalize instants to UTC before subtraction. Never parse a displayed
   local date as a UTC instant or attach a local offset to UTC clock text.
   Check chronological order against the original job and receipt. If a
   derived duration conflicts, preserve the original and issue a correction
   using the authoritative records. A missing timestamp is unknown. A failed verdict keeps
   the same clock running. A draft, build alone or successful prerequisite
   cannot close the repair. If only live proof answers the failure, time
   through that proof. Report separate independent review and acceptance.
5. Once 120 seconds elapse without a verified result, MAIN records the
   overrun against the same issue and resolves the blocking dependency
   with the owner immediately. Name what waited and why. Preserve elapsed
   time and keep working. Warden reconciles misses on the existing pass
   and verifies the change on the next comparable attempt. No new timer,
   timeout, automatic retry, reduced coverage or approval exception.

### When a repair is taking too long

Act on a known delay immediately. These are latest intervention times,
measured from the **same original failure**. Include unresolved waits and
failed checks. Use the existing handoff and loop. A restart that crosses
both thresholds needs one current assessment, never backdated entries.

- **At five minutes**, the owner audits their own work in the same turn.
  Compare time to the first applied change with time to test it. Identify
  the longest evidenced delay, the question still unanswered and what to
  change now. For example, replace repeated full sessions with a focused
  reproducer in the next eligible batch, or remove an unrelated queue dependency.
  Record the action and next decisive check. If an active job or a required
  approval must finish first, identify the release condition and prepare
  the next step alongside it.
- **By ten minutes**, MAIN resolves avoidable dependencies and reserves
  the shortest remaining path with the current owner. Split independent
  work within the authorized swarm. Warden checks the process cause and
  routes each distinct workflow defect through the
  [existing register](issues.md) with an owner and proof of correction.
  Reuse an existing entry for the same cause. Keep the product repair moving.
  In solo work the current owner handles both steps within scope.
- **Prevent recurrence.** Fix the responsible tool or test and cover the
  failure with a regression where applicable. Update the affected skill,
  rule or plan at its source. Verify on the next comparable case, including
  queue time and unchanged coverage. If no comparison exists, keep the
  improvement unverified. Review again when evidence or the blocker changes,
  without repeating the same report on each pass.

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
  [the results directory](plan/results/) for stage-level decisions and
  evidence links. Keep individual findings, repairs and verification
  history in their [issue folders](#issue-records). Check the full outgoing history
  before any authorized public push.
- Once all required checks and the authorized Git handoff are verified, MAIN
  records the accepted revision, releases reservations and reports the result.
  Stop new assignments and pause the requested goals. On explicit resume,
  reconcile the repository and evidence first. Continue an interrupted stage
  or start the next one after the recorded acceptance. A local queue alone
  cannot start work or grant permission.

### Integration ownership

The assigned specialist owns implementation and integration on its
reserved paths, including changes prepared by its helpers. Record the
installed source and independent review against the original issue.
On release of a temporary conflict, return the edit to that specialist.
Do not transfer a routine patch to MAIN for application.

For a change spanning components, reserve each side to its qualified
owner in parallel. Daybreak integrates its permitted provider changes.
The consumer owner integrates the matching caller and checks the contract
with Daybreak. The parent coordinates the combined result. Reviewers
without write reservations remain read-only.

MAIN resolves genuine ownership conflicts, checks integration evidence
and releases eligible tests. Where another writer must take over, record
the reason, exact paths, successor and observed release before transfer.
Keep the original owner accountable for confirming the integrated result.
MAIN edits product files only on explicit user direction.

## Completion notices

### Same-turn issue updates

This rule applies to every worker, including solo work, audits, cleanup,
planning and work that starts without an issue. A clean inspection needs
no new issue. Every actionable finding goes through the following steps.

1. **Identify the issue before editing.** Match the failure and required
   proof against the [issue folders](#issue-records). Reuse the matching ID
   or allocate a new one on discovery. Warden coordinates IDs in a swarm.
   Name the overview writer and reserve each supporting file for its writer
   alongside the affected source. Keep unrelated files available.
   For a new issue, initialize all four [issue records](#issue-records)
   before taking the first baseline. On each detail page, follow the heading
   and backlink with a dated fact about the finding, scope, proposed review
   or proof still needed. Mark unknowns explicitly. Headings and links alone
   fail intake. Initialization cannot count as review or verification.
2. **Capture the starting point.** Use the [public workflow commands](../tools/workflow/main/README.md#issue-records)
   in the current checkout. Run `issue-start` for the ID and assigned phase
   immediately before appending to its record. The baseline covers the
   whole folder. Keep source work parallel and sequence only the short
   start, append and finish steps for writers in the same folder. Use
   a fresh baseline for each phase. Never recreate a missing baseline
   after the edit.
3. **Write as you work.** The person or chat doing the work records its
   own result in the same turn. The repairer writes the failure, cause and
   integrated change in `repair.md`. The reviewer records the inputs, scope
   and verdict in `review.md`. The verifier records the actual check, result
   and remaining proof in `verification.md`. The overview writer keeps the
   state, owner, next action and history current. If a step cannot run, name
   the missing input, who supplies it and the event that permits a retry.
4. **Check the update before returning.** Run `issue-finish` with the same
   ID, phase and original baseline. The coordinator checks the returned
   pointer and revision against the assigned file and the actual work.
   Reject completion for a missing, unchanged, cosmetic, unrelated or stale
   update. A changed task revision, an ended turn or a released file alone
   cannot satisfy this check. Require it for direct returns and scheduled
   work before recording completion. If a check is unavailable, preserve
   the work and record the missing proof immediately. Keep the assignment
   open until a valid check covers the update.
5. **Keep ownership through proof.** An update proves only that the record
   changed. Apply [repair checkoff](#repair-checkoff) before closure. On a
   failed check or interruption, resume the same issue at its first missing
   step. Release shared resources safely even when the issue remains open.
   Warden verifies and indexes the record. Never rely on another chat to
   reconstruct the work from messages.

### Follow-through check

1. Read the latest instruction against the original requested outcome.
   Act on direct requests. Answer questions directly. Respect a narrowed
   scope or stop. Reuse consent for the same action and destination.
   For a factual question, follow the evidence to an answer in the same
   turn. Check original records, logs and the responsible code as relevant.
   If a lookup fails, check other authorized sources. Distinguish configured
   behavior from what actually ran. Never require another prompt to finish
   the inquiry. A progress update cannot substitute for an answer.
2. Use the existing handoff to check each requested outcome against the
   actual work. Distinguish assigned, started, proposed, integrated and
   verified. Confirm changes in the owning files. A count of registered
   cases cannot establish separate implementations or passing behavior.
3. Before replying, finish any remaining authorized step within reach.
   Apply confirmed corrections and follow the repair checkoff below.
   If blocked, name the exact dependency and restart point. Ask only for
   a missing decision or permission that actually prevents progress.
4. Lead with the answer requested. Report changed outcomes once, group
   concurrent completions and omit completed history from remaining-work
   answers. Never infer a defect count from review labels, or automatic
   pickup from manual dispatch. Correct inaccurate claims explicitly.
   If the evidence still cannot resolve a question, give the verified
   portion, the precise missing fact and what prevents obtaining it.
   Never repeat an unchanged status or guess to fill an evidence gap.

### Repair checkoff

Each active repair keeps its named owner until the change is integrated
and checked off against the original defect. Use the existing schedule
and operational handoff. Record the exact changed inputs, independent review,
required verification and outcome in the [issue folder](#issue-records). A proposal, partial patch, finished
chat or successful dispatch never closes the repair. Keep source readiness
separate from a verified fix and stage acceptance.

While authorized, continue directly from diagnosis through implementation,
integration and review. If another writer owns the path, prepare a separate
patch and name the integrator and release trigger immediately. On any
incomplete return, MAIN resumes the responsible worker or assigns the
released remainder to a qualified replacement in the same scheduling pass.
Reconcile existing claims before dispatch. Keep an external dependency
open with its owner and trigger, and work on other ready items in parallel.
Only verification waits for the batch release. Preserve user stops and
mandatory holds. Review readiness below governs evidence-only work.

### Reporting results

Use MAIN's existing observations. Before reusing an owner, reconcile any
unread completion against the exact assignment and evidence, including
when the same chat has begun another turn. Reuse a verified disposition
while its inputs and scope match.
Put issue outcomes and remaining proof in the [issue folder](#issue-records).
Use the handoff for operational pickup and release and evidence locators.
Report the chat name, what changed and what passed or failed once in
the next relevant update. Follow the user's requested scope and brevity.
Distinguish finished reviews and proposed patches from integrated fixes.

Keep the last reported assignment and turn in that handoff. On resume,
reconcile unreported finishes first. Never mark a notice delivered from
an idle flag or a queued message. Use the current conversation, without
extra polling, routine cross-chat sends or waiting for acknowledgment.
Continue independent repairs while notices are pending.

### Review readiness

MAIN keeps one release watch per product run in the existing loop. The
operator owns process supervision. Warden audits exceptions on its own
cadence. Reviewers never poll the operator, one another or a future file.

1. Give the exact question, evidence and reviewer in the issue folder when
   the review concerns an issue. The queue carries the assignment and run
   locators and operational prerequisites. A future assignment is dormant. It holds no
   writer, starts no turn and needs no acknowledgement. Merge duplicate
   questions on identical inputs while retaining independent verification.
2. Start only work with a usable input now. A reviewer may prepare frozen
   expectations once. Save that output and end the turn immediately if the
   remaining work depends on release. Apply this rule to current waits too.
3. On actual release, MAIN checks the matching attempt and available
   evidence once. Start eligible independent reviews together under current
   authorization. A failed run can still supply useful evidence. Keep
   unreached checks open and dormant. Route the actual failure immediately.
4. On resume, reuse the recorded attempt, owner, evidence and verdict.
   Do not reactivate a review for an unchanged input or count a queued
   assignment as running. If a second watcher appears, end its wait at
   the next safe boundary without interrupting any live job.

### Watchdog intake and transfers

Watchdog reads changed operational events and canonical issue pointers within
the existing authorized scope. Key each intake signal to the assignment,
exact input revision, owner and trigger. Record only the pointer, operational
status and matching pickup or receipt. Preserve issue facts and closure
decisions in the canonical folder and use the existing schedule.

For movement already authorized by MAIN, retain the transfer receipt and
verify the named destination's actual pickup against the exact assignment,
revision and scope before accepting the operational transfer. Until then
keep the transfer pending and preserve existing ownership and holds. A
delivery receipt, idle flag or silence alone does not establish pickup.

Retire superseded or verified-closed work from active intake once the
replacement or Warden's closure is confirmed. Preserve the original
assignments, failure and release evidence, and transfer receipts. MAIN
retains dispatch authority, grants and tests. Warden retains closure, index
and Git ownership. Watchdog continues within existing stop, hold, messaging
and monitoring limits.

## Continuous loop when requested

### Startup and missed checks

On an authorized monitoring start or resume, MAIN records the scope,
stop condition and current Watchdog and Warden bindings in the existing
queue. Reconcile any surviving turns before waking an idle owner. Use
[short wakes](plan/delivery.md#short-wakes) within messaging authority.
Verify each owner's first dated result in its [local record](#local-records)
against the current assignment. A restored chat, sent message or previous
session's timestamp cannot establish coverage.

During active work, handle changes immediately. Watchdog checks changed
handoffs and missing pickups. Warden checks changed review, closure and
index evidence. MAIN handles scheduling and releases. Deliver only the
changed pointer to the responsible owner when authorized. Deduplicate by
assignment, revision and event. A targeted check does not reset the next
full pass. Keep each authorized turn active through bounded waits.

For each full pass, set the next deadline from its actual completion UTC
plus the [role's interval](#monitoring-intervals). Before waiting or taking
another block of work, subtract the current UTC time, the time needed to
complete and record the next pass and the scheduling margin from that
deadline. Use observed durations under current load. After a miss, increase
the allowance by at least the observed excess for the recovery checks.
Recompute after each block. Never add a full interval after processing.

Warden checks this budget between closures and before a long review,
validation or archive step. If the next step cannot fit, split it at a
safe boundary or run the full changed-record audit early. Keep running
jobs intact and resume the saved step without repeating completed work.
When a duration is unknown, use bounded steps and check the clock between
them. Record the audit's actual completion, inputs checked, elapsed time,
excess and next deadline in the existing record, even on a quiet pass.

At each reconciliation, MAIN checks the latest actual Watchdog and Warden
passes. Watchdog tracks MAIN's last reconciliation. Warden checks MAIN
on its normal pass. If MAIN is overdue, Watchdog handles the recovery
notice to MAIN. Warden takes over only if Watchdog is also unavailable.
Watchdog never contacts workers or takes over dispatch.

When an interval expires without a result, record the gap and last
verified time. Within authorized monitoring, messaging and nudge scope,
the responsible owner checks the current turn and sends one recovery
wake to the idle chat without waiting for a user prompt. Deduplicate
against the existing handoff by role, assignment and last verified pass.
Do not interrupt an active turn or retry a denied send. Reconcile missed
changes once. Use the late full pass as the new baseline. Require two
successive full-pass intervals within the limit before reporting recovery.
A further miss restarts that count. Keep every recorded gap. Preserve live jobs,
holds and existing ownership. If no wake is available, record the pending
pickup and continue independent work. Never count a missed pass as completed.

If every turn ends, events and files cannot wake the team. Report the
uncovered interval at the next authorized pickup. Do not promise unattended
recovery without an independently verified wake mechanism. A pause, stop
or stage boundary ends monitoring and cancels pending recovery wakes.

### Monitoring intervals

- MAIN acts on completion and failure immediately. The **once per live
  minute** reconciliation catches missing events. MAIN alone checks core
  product turns against assignments. On each event, reconcile the affected
  handoff, apply [parallel assignment](#parallel-assignment) and record the
  [completion notice](#completion-notices) when the turn finishes. Use bounded
  completion waits only for active dependencies after ready work is routed.
  Do not sleep through a ready handoff or start a second roster scan.
  MAIN reads routine worker results from their records. Do not copy worker
  messages, logs or reports to Warden.
- **Every 30 seconds** during authorized Stage One monitoring, Watchdog
  applies [Watchdog intake and transfers](#watchdog-intake-and-transfers)
  to changed operational pointers and expected pickups only. Skip valid
  waits and running jobs. Watchdog cannot assign writers, message workers
  or release tests.
  Pause on a user stop, pause or Stage One acceptance. Record actual
  intervals separately from requested cadence. Never replay missed ticks.
- **Every five minutes** Warden applies the [workflow audit](#workflow-audit)
  to changes since the last actual pass. Skip roster scans. Inspect a worker
  only for a specific bottleneck, missed pickup, stall or assigned handoff.
  Record actual UTC times, intervals and gaps. Check once after a delay.
  A bounded issue update or a chat status cannot count as a full audit,
  restart a paused goal or fill a missing interval.
- During authorized refill, MAIN prepares the next useful task before
  completion. On a task's terminal handback, check the current Queue scope,
  user stop or pause, and stage acceptance before routing. Stop held work
  immediately. After Stage One acceptance, continue only backlog work the
  user has separately authorized.
  1. Match the task, attempt and terminal to the owner handoff. Release
     only claims the owner handed back and whose last consumer has released
     them. Keep failed and unstarted attempts distinct. If a claim is still
     held, record the exact blocker and next release trigger.
  2. In the same handoff, take the highest-priority eligible item from
     the live Queue, including later groups with independent inputs. Bind
     the issue, named owner, action, input revision and release condition.
     A schedule, prepared packet or priority entry does not authorize a
     command. Use the existing exact release for execution or record the
     separate source or evidence assignment that can start now.
  3. Route that assignment once and verify actual pickup in its owner
     record. Record terminal, claim release, delivery and pickup UTC for
     the same attempt. A successful delivery is not pickup. If the next
     task cannot start, record the named constraint and continue with any
     eligible independent work. Do not wait for a timer, emit a status-only
     wave or reserve a path before its actual handback.
- For product work, Warden may deliver only an exact READY entry delegated by MAIN
  to the named idle owner with user authorization for messaging. Recheck scope,
   prerequisites, current turn, holds and reservations immediately before sending.
  Use [Short wakes](plan/delivery.md#short-wakes) with the delegated assignment
  file. Log the delivery ID once and verify pickup. MAIN must not also send it.
  Warden cannot change product scope, reassign active work or accept results.
- MAIN consolidates worker gaps lasting a minute. Warden records exceptions
  on its own interval. If nudges and messaging
  are authorized, send one actionable request to MAIN for missed routing or to
  an idle owner for unfinished assigned work. Use the short-wake route for
  the existing assignment. Deduplicate by task and observed
  state. Never interrupt active work, wake completed work without new scope,
  retry a denial or send routine reports. Record restrictions locally.
- **Every five minutes** each checks its own goal during its normal pass.
  Reuse the [startup and missed checks](#startup-and-missed-checks)
  observations. Do not schedule substitutes. On return reconcile turns,
  jobs, revisions and evidence first.
  Never reset goals or override user pauses, budget limits, actual platform
  restrictions or Daybreak's scoped security holds. A consumer referral does
  not stop Daybreak's independent assessment or permitted work.
- End at the agreed stop condition. Record remaining gaps and release owned
  reservations. Report the feature, verified result, remaining work and blocker.

## Build capacity and acceptance

For each Rust build or test that uses Bevy, the operator identifies the
compatible Cargo target before release. MAIN checks the proposed reuse
or the specific reason a cold build is required. Apply
[Bevy build reuse](skills/tooling.md#bevy-build-reuse) on retries too.
Use the existing job record. Keep each run's logs and receipts separate.

Functional work has no global slot, build-count limit or queue position.
Start disjoint eligible work together after applicable holds clear. A queue
entry records ownership. No global busy or free marker governs admission.
Only a performance measurement may reserve a quiet window for the machine.
Name the metric, affected resources, start and end. Release the window
as soon as measurement finishes. Collecting incidental timings during
functional work does not make it a performance run.

For a real conflict, name the exact input, writer, output, live process,
port, device or resource shortfall and the condition that clears it. Use
disjoint outputs where supported. Otherwise wait only on that dependency.
Preflight, preparation, an unrelated review and the Warden interval
never reserve the machine. Keep approvals, ownership and stop conditions
in force. Recheck current facts at launch and release each resource promptly.

Reserve shared helpers before dispatch for each command that reaches them,
including work that runs before a test starts. On primary Windows the ordinary
server, client, inline client and both trial suites prepare the same launch
supervisor. Reserve that target for one job at a time. Checking that its lock
is free at preflight does not reserve future access. Keep the native lock check
and refusal in force.

Release the supervisor reservation after verifying the matching run-private
copy, cooperative unlock and the end of shared access for that command segment.
A fresh run-scoped native log directory can help identify the post-preparation
stage. A file timestamp or private image alone cannot prove unlock. If the
earlier release cannot be verified, use signed terminal and writer handback.

Track the shared private-file helper target separately. Its run-scoped
`native-logs/rust-<profile>/private-files.json` follows the verified copy into the
selected harness. Match the run, suite, helper hash and selected harness against
the handback. The Cargo prebuild exit precedes the copy. Require confirmed
release of shared access and account for any later shared access before handing
the target to the next job. If the runner cannot reserve individual steps,
retain both claims through the verified handback for both helpers or through
signed terminal and writer release. The first suite may keep running its
private tests after handback. Keep independent jobs moving and leave lock files
in place.

### Issue recovery

On startup, compaction or handoff, apply [parallel assignment](#parallel-assignment)
and check the latest user scope, stage,
pauses and limits. Confirm the role in the applicable [session guide](#set-up-a-session).
Check the queue header, [open list](issues.md) and the linked issue pages. Reconcile active workflow
reservations and assignments with the exact handoff named for each affected
task. A displayed summary can lag both sections. Use the controlling decision,
actual turn, running jobs, changed inputs and original evidence. Preserve
holds on conflict. Neither a stale timestamp nor an app exit proves completion.

Reuse surviving chats. If local records or chats are missing, follow
[recovery on another PC](plan/delivery.md#recover-on-another-pc).
Do not duplicate an active assignment or assume an old authorization is
still active. On an authorized resume, continue from the first incomplete
step. A closed app may interrupt execution. Do not count missed passes.

### Issue records

Use one canonical folder at `markdowns/issues/WS-###/` for every issue.
On intake assign or reuse a stable ID. One accountable lead maintains the
overview and coordinates one writer per file at a time. The repairer,
independent reviewer and verifier record their own results under
[same-turn issue updates](#same-turn-issue-updates). Serialize only the
folder baseline, append and finish operations. Keep independent work moving.

Begin `README.md` with `# WS-### — short title` and
`[Issue register](../../issues.md)`. Give the actual stage as
`**Stage** Stage 1` where applicable, followed by standalone `**State**`
and `**Owner**` lines. For open issues, put one standalone `**Next**` line
directly after the owner. Give the decisive action and its trigger without
a pipe character. A Closed overview instead records `**Closed UTC**`
and `**Archive UTC**` immediately after Owner. Closed UTC is the verified
`YYYY-MM-DD` or `Unknown`. Archive UTC is the same verified date or the
explicit actual initial UTC archive admission date when closure is unproved.
Open overviews omit both fields. A reopened issue may list known previous
archive dates as `**Earlier archives** YYYY-MM-DD, YYYY-MM-DD` after its
status fields. Preserve those dates and their original archives. Use exactly
one state:
Needs repair, Repairing, Review, Integrated pending offline verification,
Pending live verification, Verifying, Awaiting prerequisite, or Closed.

Keep the overview self-contained in this order:

- `## Finding` preserves the original public symptom, relevant earlier
  details and established cause.
- `## Repair and review` records the correction, named integrator, actual
  integration, exact reviewed input and attempt or revision identity,
  reviewer, scope and decision. Link `[Repair](repair.md)` and `[Review](review.md)`
  using these relative destinations in each issue overview.
- `## Verification` records matching proof, passes, failures, superseded
  evidence, remaining scope, blockers and release conditions. Link
  `[Verification](verification.md)` and distinguish offline from live proof.
- `## History` dates state and owner transitions, decisions, correction of
  earlier facts, failed and passing results, reopening and independent closure.

The supporting files start with `# Repair`, `# Review` and `# Verification`
respectively and link back with `[Overview](README.md)`. Keep detailed
evidence and dated records there. Each file relies on the overview for
current state and owner. In repair.md give the applied fix and script
changes, repo-relative paths and verified revision or before/after hashes.
Use a safe diff excerpt or immutable source reference when available.
Mark unavailable identities or originals Unknown. Link between issues with `../WS-###/README.md`.
Reuse a review only while its inputs and scope match. Review the affected
delta after a change and retain the applicable earlier verdict.

All authored issue facts and history belong in this folder. Write Unknown
for missing facts. Preserve legacy records and original machine evidence
where they are. Outside the folder, use issue IDs, links, evidence locators
and hashes, and the operational records needed for assignments, pickup,
reservations and release. Publish only safe technical facts and role names.
Keep machine paths, private data, unpublished details, credentials and
protection internals out of the issue documents.

Warden derives the [issue register](issues.md) from the overviews. Under
`## Open`, give one row per unresolved ID with bare ID, short title linked
to `issues/WS-###/README.md`, owner, state and the overview's Next value.
Keep progress and exact open counts by stage and all seven open states
outside that section. Under `## Closed` retain only compactly grouped
linked IDs. Retain the closed issue folders.

After failed verification return the issue to repair and record the original
failure and affected review scope in the same folder. Close only after named
integration and required independent proof. Date the decision in the folder,
then derive the Closed link and updated open counts. Reopen the original ID
for recurrence or invalidated proof, recording the changed inputs and next
decisive check.

### Publish issue archives

Warden prepares the permanent public daily archives at the authorized Git
handoff. From the verified main checkout, use the released workflow CLI
image digest and the offline Xmake route:

```text
xmake ws -P tools/workflow/main --offline --cli-sha256=<released-digest> codex <issue-command>
```

Use only `archive-issues`, `generate-issue-index`, `check-issues` and
`check-issue-archives`. The route verifies the approved image and preserves
its output and exit status. Index generation prints to stdout for Warden's
write. Use the approved direct CLI route only where its release applies
while the Xmake forwarding route is pending verification.

1. Review each admission against the issue overview, verified closure and
   original evidence. Use the UTC date of the verified closure. Convert a
   recorded timestamp using its explicit offset. When the closure date is
   unproved, keep Closed UTC as Unknown and explicitly record the actual
   initial UTC archive admission as Archive UTC. Resolve conflicting dates
   before admission. The CLI's current UTC day distinguishes the active
   archive from finished days.
2. Run `archive-issues` with archive writer ownership. It reads canonical
   closed folders and their Archive UTC values directly. Catch up eligible
   missing days on the same publication pass. A day's archive is
   `markdowns/issues/archive/YYYY-MM-DD.zip`. The active UTC day's archive
   accumulates closed snapshots without duplicates. Keep finished day
   archives immutable. If reconciliation needs an addition to or change in
   a finished archive, stop that publication scope and report the exact
   discrepancy. Never silently shift a date or substitute a different
   day's archive.
3. Archive only byte-identical public `WS-###/README.md`, `repair.md`,
   `review.md` and `verification.md`. Store permitted public script or
   patch excerpts inside repair.md. Keep binaries, caches, private
   artifacts, raw evidence and workspace paths outside the ZIP. Preserve
   earlier archive bytes and the dated issue history on reopening. An open
   issue's current files are ineligible for archiving.
4. Generate the derived index after archive creation with
   `generate-issue-index`. Keep `## Daily archives` after `## Closed` when
   archives exist, link actual days and label the active UTC day provisional.
   Before staging, run `check-issues` and `check-issue-archives`, resolve
   discrepancies and verify the staged issue and archive scope. Retain the
   readable canonical folders alongside their archived snapshots.

Use the existing publication handoff. The UTC date establishes archive
grouping and does not trigger a timer, daemon or independent release.

### Backlog limit

Count distinct unresolved IDs in the authorized stage, including issues
awaiting proof. Reconcile the [open register](issues.md) with the canonical
issue folders on intake, recovery, dispatch, release and closure. MAIN and
Warden include new findings immediately even while the derived index lags.
Show other stages separately in the same register. Deferred future issues
neither trigger nor prolong the active stage's repair-only hold. Never
move an issue to another stage to change this count.

At 16 or more, stop unrelated work and new feature intake. Direct available
owners to the existing issues until that stage reaches zero. Continue the
investigations, fixes, independent reviews, builds, checks and cleanup
needed to resolve those issues. Prioritize shared causes and release every
independent repair or proof that is ready. Dropping below 16 during recovery
does not end it. Record entry and exit in the current queue. A real scope
restriction remains in force. Clearing this hold does not grant stage
acceptance, authorize a new stage or release any other hold.

Never hide a new defect to meet the limit. At capacity, fix a new finding
immediately with its owner. Record any excess truthfully in the same register
until proved. Repeated observations of one failure retain the original ID.
Keep distinct failures separate even when one fix addresses several.
Apply [repair checkoff](#repair-checkoff) and [issue records](#issue-records)
to each. Reconcile the count against the remaining open IDs. A handoff,
source edit or diagnostic cannot lower it.

### Verification order

At every pickup, release and handback, give actual verification and
[repair checkoff](#repair-checkoff) priority over more planning, staffing
or status collection. Use this order for each independent issue in parallel.

1. If matching evidence already proves the fix, review it and complete
   checkoff now. During a swarm the owner records the result and Warden
   verifies closure without waiting for the next periodic audit.
2. Otherwise, as soon as the [repair batch rule](#repair-batch-rule)
   permits, MAIN releases the decisive check. The operator applies the
   [invocation check](#invocation-check), starts it in the same scheduling
   pass and records the actual start and terminal receipt. An unstarted
   command needs the exact unmet condition, owner and next trigger.
3. On failure, preserve the original result and repair the affected path.
   Run the reviewed regression and required dependent checks on the new
   inputs. Continue unrelated releases. On success, check off every issue
   whose full proof is satisfied, even if other cases are still running.
4. Use spare capacity for the next repairs, reviews and preflight.
   Track actual starts, passes, failures, verified closures and remaining
   proof separately. Assigned chats, proposed commands, a clean parse and
   a diagnostic run cannot substitute for passing execution.

At pickup and every change, map each open issue to the required evidence.
Reuse matching results. For work outside the multiplayer loop, run the
smallest decisive check. Keep mixed issues open until all required evidence
passes. A fixture cannot prove real gameplay.

### Multiplayer repair loop

After an affected repair, default to the [full Windows multiplayer suite](plan/acceptance.md#first-playable-decision).

1. MAIN groups the reviewed steps into one conditional release under the
   [repair batch rule](#repair-batch-rule). Map each required case to its
   actual inputs and predecessors. Run a separate focused check only for a
   direct prerequisite or an observation the suite cannot supply.
2. Start independent checks together. Give the multiplayer path first use
   of the next available shared resource. Preserve running jobs. An unrelated
   offline result, issue update or acknowledgement cannot hold up launch.
3. Advance from compatible builds through staging, visible sessions and
   validation automatically on verified predecessor results. Use one Xmake
   entry for the scripted run. Until integrated, operators follow the same
   order with existing commands. Recheck current authority, holds and inputs
   at each [invocation](#invocation-check). Give advance notice before each
   graphical case without requiring a reply.
4. On failure, preserve the original result and stop only affected successors.
   After repair and review, resume at the first invalidated step with fresh
   outputs. Reuse unaffected proof. Count every required case, including
   unstarted cases. Keep diagnostics, failures and missing proof separate
   from passing evidence. Independent review and MAIN acceptance still apply.

### Repair batch rule

This standing user decision governs every test start, including retries,
individual cases, synthetic checks and jobs already queued. It supersedes
immediate retest instructions throughout the plan and skills. No timing
target, prior approval, file release or restart overrides it.

Apply the [backlog limit](#backlog-limit). Group checks by actual dependencies.
For each group, complete and independently review its actionable repairs,
then verify the integrated change. Keep the same owner through proof.
Run ready groups alongside unrelated repairs. Repeat repair and verification
on affected paths, reusing matching passing evidence. Before acceptance,
cover every required case, including all missing or invalidated results.

Release every ready independent check in the same scheduling pass.
Group only by shared inputs and dependencies. No fixed issue count,
staffing target or unrelated review gates a release. Record each ID,
owner and required proof. Share an invocation when it proves several
issues, verify each original failure separately and check off each
verified resolution immediately. Return failures to their owners for
repair and the applicable rerun. Refill capacity as each dependency clears.
Sequence only actual conflicts under [build capacity](#build-capacity-and-acceptance).

Before pairing fixes with running checks, compare planned writes against
the inputs the producer reads and rechecks at completion. Include directory
descendants, generated inventories, helper builds, shared caches and outputs.
Reserve those actual paths through the final comparison even if the launcher
lists fewer files. Isolate conflicting outputs or sequence only the conflict.

Before recording final inputs for a command, check changed first-party text
that the command or its descendants actually read, including new files outside
the index. Check for whitespace errors and mixed line endings while preserving
the repository's expected line endings. Git's ordinary diff omits untracked
files. Check applicable new files against an empty file without staging them.
Correct only affected text before execution. Preserve byte-exact fixtures and
vendored files. Reuse the check while the applicable file hashes match.

Use the [issue register](issues.md) as the single work list. Apply
[parallel assignment](#parallel-assignment) before dispatch. Divide one batch by
responsibility and put each owner's ordered list, dependencies and expected
evidence in the assigned file. Use one [Short wake](plan/delivery.md#short-wakes)
under existing messaging authority. Owners continue through ready items in
that file and read only changed material on return. Append changes to the
same record. Avoid repeated broadcasts, acknowledgements and status requests.
Interrupt only for a material change, failure, conflict or user stop.

Use the combined review to trace each changed execution path from the producer
through its adapter, wrapper and next consumer, including later commands in
the batch. Compare their assumptions against retained outputs from the same
platform and toolchain. Check success and early failure, including the original
exit when a receipt is absent, the actual artifact path and receipt field
types, and the run and input identities the next command will read. For timed
handoffs, account for work before the cutoff and keep cancellation, drain and
closure evidence distinct. If retained evidence cannot prove a path, record
the exact missing case with its owner and reviewer in the current batch.

Review each group's combined source before its release. Record results
in one batch record as they arrive. Preserve independent reviewers and
each case's verdict. Reconcile the full set for acceptance without
delaying individual checkoffs. Reuse matching checks.
Report a failure immediately and stop dependent starts. Identify the
affected cases, shared inputs and reason. Review only the changes and
affected dependencies before releasing them again.

Before starting an affected invocation, verify the exact script and arguments
it will use. Check changed or generated scripts with the syntax rules of the
actual interpreter and version, using a parse-only check where available.
Check argument quoting, required fields and supported options for the released
command. Reuse a matching review for unchanged scripts and arguments. A syntax
check does not run the script or prove its behavior. For PowerShell, compare
assignment targets, loop variables and parameter names case-insensitively
against the intended interpreter and session's read-only and constant
built-ins, including automatic variables such as `$HOME`. Use task-specific
local names. Check that helper calls resolve to the intended command or
function in that session, including alias precedence. Use full cmdlet names
for evidence readback. A parse-only success does not establish these bindings.

Review the final merged script, including generated helpers. Match changed
calls to the definitions the child actually loads. If the launcher replaces
the child environment, compare it with the platform backend's required
values for the interpreter, compiler and linker. On Windows include the
system root and system tool paths. Keep private temporary directories and
compiler settings isolated. Reuse that review while these inputs match.
If a child fails to initialize, preserve its own exit and error and record
the commands it never reached.

For scripts that read records, use the invocation's exact reader options to
check accessed keys and their casing, required and optional fields, and value
types and shapes against each actual producer's retained records. Check
historical and current schemas separately when both are inputs to the same
command. Reuse the check when the reader and input records still match.

On Windows, derive the longest relevant paths from the actual checkout, slot
or scratch root and the tool's output layout. Include generated case labels,
target and profile directories, hashed build names, filenames and extensions
for files the command will create or open. Check the limit of the component
that performs that operation, including child tools. Use matching retained
paths or a bound based on the producer's naming rules when a suffix is not yet
known. If the planned invocation exceeds that limit or has a script or argument
error, record the affected path or input and correct it before starting that
invocation. Keep unrelated releases moving. Recheck changed inputs at the
start boundary without rerunning matching checks or probing unrelated paths.

MAIN names the released [suites and cases](testing.md) and their inputs.
The master and suite scripts coordinate test execution. A chat can own
a repair or review but cannot stand in for either script. A batch selection
never grants permission for a later start. Keep rejected, unstarted and
incomplete cases visible in the combined result.

1. **Identify dependencies.** Reconcile all open findings and incoming
   failures with the current queue and owner records. Unknown status, missing
   owners, blocked fixes, failed prerequisites, proposals, outstanding edits
   and unreviewed corrections all count as remaining work. Schedule every
   item. Start independent corrections together. For each affected check
   name the missing input, conflicting resource or failed prerequisite and
   the event that clears it. Do not add a separate polling loop.
2. **Review the combined change.** MAIN records one dated batch in the
   existing queue with the input revision and changes, every open ID, its
   disposition, independent review evidence, remaining repair count and
   expected checks. Reference the current schedule and update changed rows.
   Only integrated, reviewed fixes awaiting execution
   and genuine evidence-only obligations with no remaining correction
   can enter verification. Keep these issues open until proved. A known
   failure cannot be relabeled as missing proof to get past the hold.
3. **Release ready groups.** For ordinary verification MAIN confirms no
   remaining repair affects the selected checks or their inputs. An unrelated
   open ID or register edit cannot invalidate a release. Combine compatible cases,
   reuse identical inputs and run independent suites together. Preserve
   dependencies, distinct verdicts and all required acceptance checks.
   Apply the [invocation check](#invocation-check) to every separate start.
   If a selected failure requires fresh observations to diagnose, apply
   [diagnostic admission](#diagnostic-admission) instead of ordinary verification.
4. **Feed failures back.** A predeclared negative control passes only when
   the expected refusal and unchanged state are observed. A different refusal,
   absent evidence or unexpected acceptance fails the control. For a
   deliberately faulty fixture, require the precise predeclared discrepancy.
   On a new failure, follow [resume after a failure](#resume-after-a-failure).
   Warden audits release and start times in its existing pass, recording any
   premature start separately.

#### Resume after a failure

1. Preserve the failed receipt, full original selection and passing receipts.
   Pause only unstarted work that depends on the failure or invalidated inputs.
   Keep running jobs and independently released work in place.
2. The owning specialist diagnoses and repairs the affected path promptly.
   Independently review the installed correction and identify changed inputs
   and predecessor receipts. Record the next eligible action and its owner.
3. Once MAIN releases the corrected inputs, apply the
   [invocation check](#invocation-check). Start a fresh linked run at the first
   failed or invalidated prerequisite. Retry only affected checks. Reuse only
   complete passing receipts whose inputs and predecessors still match.
4. Resume pending successors as their verified prerequisites clear. Distinguish
   reused proof from fresh execution. A failed retry returns to diagnosis.
   User stops, cancellation, and applicable approval and release gates remain
   in force. Full acceptance requires evidence for every mandatory case.

### Invocation check

For every swarm command including setup and retries, match the current
operator and pickup to [coordinator-only execution](#coordinator-only-execution).
When MAIN is the operator, require the user's direct assignment of that
command in the release. If any required assignment or pickup is missing or
mismatched, record zero starts and return the command for assignment.
For ordinary and diagnostic releases,
finish setup first. Verify the inputs,
permissions, resource ownership and absence of duplicate starts. Immediately
before each command, even in the same shell, check the queue header,
active reservations, assignments, user holds and new findings. Reconcile
relevant peer handoffs and original terminal receipts. An absent or failed
required producer stops its consumers. A peer outside the command's
dependency chain cannot stop the start. If the dependency is unclear,
resolve that specific relationship before consuming the disputed input.

Re-read MAIN's full decision for this batch and command, including superseding
directions. Match a withdrawal to its exact release or affected resource.
A reference to another job in the explanation does not withdraw that job.
Use the scoped record when present. Reject ambiguous or contradictory
authority for the affected command. Always honor a current user stop.
Check both active queue sections and the actual input and operator bindings.
An unrelated edit to the queue or register cannot cancel a valid release.
Require a current unambiguous release, unchanged command inputs, no
applicable hold and no failed prerequisite. Otherwise record the reason
and zero starts for that command. Record the
start and invoke the prepared command together. Repeat the check after any
interruption or extra setup. This cannot guarantee an atomic start.

### Diagnostic admission

On pickup, each release and before waiting, MAIN applies this decision
in the existing authorized stage loop. It replaces requests for a routine
one-off diagnostic exception. Keep one register and one combined review.

1. **Repair first.** If any fix can be made from source or retained evidence,
   schedule it now. Resolve missing instrumentation, edits, reviews and
   prerequisites affecting the capture first. Keep unrelated checks running.
   Reuse recorded evidence wherever possible.
2. **Classify unresolved failures explicitly.** For each one, the owner
   and independent reviewer must agree on the exact missing observation,
   why existing records cannot answer it, the competing explanations and
   how each outcome changes the repair. Verify the capture path is present.
   Keep the failure open and counted separately from completed repairs.
3. **Release once.** When the capture path is ready and each selected
   failure is classified above, MAIN automatically records a
   diagnostic-only release in the existing queue. Bind the finding IDs,
   input revision, owners, minimum necessary commands, expected evidence
   and stop conditions. Group compatible captures. No broad suites, stage
   advancement or automatic retries. All existing scope, approvals, user
   stops and immediate prestart checks apply. A previous release is never reused.
   For a registered `test-case`, `test-suite` or `test-batch` capture include
   `--diagnostic` before the command. Confirm the master's diagnostic
   designation in the retained record. A flag cannot authorize a start.
   Other routes, including live commands, require their own approved
   capture procedure. Keep every such outcome outside acceptance.
4. **Consume once.** Close each capture on completion or failure. Withdraw
   only dependent unstarted work on a failure or invalidated input.
   Review captured records together, route every actionable finding and
   repair missing capture evidence before another attempt. Never repeat
   an unchanged inconclusive run. Diagnostic results cannot close an issue,
   count as a passing test or replace ordinary verification.

### Specialist lifecycle

Use the [16 base roles](plan/delivery.md#base-team-and-specialist-chats)
and one project-wide pool of **up to 16 temporary specialist chats**.
During authorized work, MAIN manages the pool through the existing queue
at dispatch, completion and recovery. No separate timer or second queue.

1. **Offload by default.** Start independent repairs, reviews and checks
   together as soon as their own prerequisites clear. Use a specialist
   for each distinct deliverable that can proceed in parallel. Keep
   working on the parent's part. Never wait for a full batch or create
   unnecessary work to fill slots.
2. **Reserve once.** Match the project, assignment, role and current
   inputs against existing work. Count each reserved, starting, active,
   paused or retiring temporary chat once across all parents. Pending
   creates and restores count immediately. Reserve available slots in
   the existing schedule before dispatch. If capacity is unknown, reconcile
   it first. When full, keep eligible work with free base owners or take
   the next ready item as a slot clears. Respect lower platform limits.
3. **Start and confirm.** Reuse the matching assignment when present.
   Otherwise create a project chat in the existing checkout named
   `WRECKSHOP · <issue ID> · <task>`. Use the assignment key for work
   without an issue. Give each worker a distinct scope, files, expected
   result and reviewer. Send a [short wake](plan/delivery.md#short-wakes)
   to its record. Verify actual pickup. On an ambiguous creation result,
   check the live roster before retrying.
4. **Retire promptly.** Require the [owner's update](#same-turn-issue-updates),
   review and passing proof for the assigned scope. Preserve its public
   record and original evidence. Confirm release of jobs and reservations
   and actual pickup of any continuing responsibility. Archive the
   finished temporary chat immediately using the [chat archive labels](#chat-archive-labels).
   Verify removal from the active list before reusing the slot.
   A failed archive retains its slot.
   If the larger issue is open, archive the finished assignment as
   `KEEP` after verified handoff. Restore it only for a concrete need.
   A completed review or preflight never proves the underlying fix.
   Never retire a base role, paused assignment or unfinished repair this way.
5. **Resume without duplicates.** If a verified match needs to resume,
   reserve a slot before unarchiving it. Recheck scope, holds, inputs
   and ownership. Restore the active title before dispatch. When history
   is unavailable, recover from the issue folder. A restored chat carries
   no previous grant.

### Chat archive labels

MAIN applies this rule at an authorized chat archive, handoff or restore.
It changes only the chat title. Keep the [issue records](#issue-records),
daily ZIPs and original evidence intact. The [specialist lifecycle](#specialist-lifecycle)
still determines when a chat may retire.

1. **Identify the chat.** Match the local chat ID to the assignment and
   any owning issue folder. Preserve the original title and task wording.
   For a single issue, keep its ID immediately after `WRECKSHOP ·`, adding
   it once if missing. Keep the existing role or assignment name for a
   broader chat. Never infer an issue from a similar title.
2. **Choose one prefix.** Default to `KEEP · ` for open or uncertain work,
   useful history, expected follow-up and chats spanning several issues.
   Use `DEL · ` only when the issue is verified closed, its repair, review
   and passing evidence are recoverable without the chat, all jobs and
   reservations are released, and no dependency or expected follow-up
   remains. A completed subtask alone is insufficient. Neither prefix
   authorizes deletion. Deletion requires a separate explicit user request.
3. **Apply and verify.** Replace any existing archive prefix instead of
   stacking prefixes. Rename before archiving, then verify the title,
   chat ID and archived state. Record the result in the existing local
   handoff. If a change fails, preserve the chat and record the pending
   step. Keep it out of dispatch and retain its slot until retirement is
   confirmed. Repeating a completed operation leaves the title unchanged.
4. **Recheck on change.** At verified closure, MAIN checks any earlier
   `KEEP` chats for that issue against the same deletion review criteria.
   When an issue reopens or a dependency returns,
   immediately treat its archived chats as `KEEP` and replace any `DEL`
   prefix. If renaming is unavailable, record the correction for the next
   authorized opportunity. Recheck the issue before any deletion review.
   Browsing history grants no assignment. On authorized return to active
   service, remove the prefix, verify the restored title and binding,
   and follow the normal pickup rules.

| Example title | Reason |
| --- | --- |
| `KEEP · WRECKSHOP · WS-123 · Client retry` | The task passed but the issue still needs live proof. |
| `DEL · WRECKSHOP · WS-123 · Client retry` | The issue later passed all checks and nothing depends on the chat. |
| `KEEP · WRECKSHOP · Voice · Previous` | The historical chat covers several decisions. |

### Parallel assignment

Every WRECKSHOP owner, including specialist leads, applies this rule at
startup, resume, compaction, each incoming or outgoing message, pickup,
handoff, completion and changed dependency. Use the existing assignment
record. Check only changes since the preceding decision. A status question
does not start new work.

Apply the [specialist lifecycle](#specialist-lifecycle) to independent work.
At retirement use the [source family
map](testing.md#first-party-ownership-map) to identify a regular recipient.
Preserve issue IDs, original failure times, changes, review status and
next proof in their [issue folders](#issue-records). Keep reservations and
pickup or release pointers in the handoff. If regular work is paused,
leave pickup pending in the schedule. On authorized recovery MAIN
reconciles actual releases before reassigning writes and records the
receiving owner in the same schedule. Warden reconciles the same issues.
Exclude retired chats from routing and capacity. A handoff cannot establish
pickup or release work.

Apply this decision to every assignment, including small tasks that can
run alongside other work. Target 99.99% parallel scheduling coverage.
Use the existing schedule to count distinct original assignments scheduled
in parallel against all assignments in the batch. Count a parent once
regardless of retries, messages, slices or helpers. Keep serial exceptions,
blocked and unassessed work visible in the denominator. Report raw counts
and unknowns when incomplete. Track confirmed concurrent pickup separately.
Never split a trivial task into make-work or assume execution from a plan.

Use parallel subagents for substantial tasks where permitted.
For work spanning multiple components, scenarios
or independently reviewable changes, identify separate deliverables before
coding. Start qualified subagents on ready independent pieces together
while the parent works its own piece. After matching, split remaining
work within each parent's reservation even when `Plan.ByHelper` is empty.
Count active and promised capacity once across all parents. Keep one
writer per path, preserve reservations and keep sensitive decisions with
Daybreak Lead. Do not recursively duplicate an assignment.

Carry the scope, allowed delegation, writer paths, dependencies, pickup
evidence and next release trigger in the existing handoff. Record the
specific reason and recheck trigger for each serial exception. Reconsider
it on that event. Return unsplit separable work to its parent for immediate
decomposition while unrelated assignments proceed. Confirm pickup from
actual worker activity. Integrate
and return one result per parent. Reuse current decisions without extra
polling, broadcasts or repeated dispatch. Respect any task-specific consent
requirements, user stops and capacity limits. This rule never grants
cross-chat messaging, test execution or permission to restart paused work.

In an authorized turn MAIN reconciles the full schedule once on pickup,
recovery or `Reconcile`. Then check changes in both active queue sections,
the roster, claims and linked jobs. Read changed signals from
`.data/team/Execution/Watchdog.md` if present. Reconcile each against
live claims, holds and inputs before routing through the same queue.
Never wait for a heartbeat or treat a signal as dispatch or pickup.
Reconsider changed work, completion,
failed pickup, release and spare capacity immediately and before waiting,
even when queue text is unchanged. Ignore cosmetic churn. Resolve unknown
facts from source. Never infer availability from silence.

Rematch only affected unclaimed work. Preserve claims.
Split by actual prerequisites and write conflicts. Keep a shared file with
one writer and separate independent preparation. A common issue, lead,
reviewer or test hold alone never serializes permitted source repairs.
Use the [Daybreak split](team-codex.md#daybreak-work-distribution).

After reconciling claims, match work requiring a primary owner first,
including when helper capacity is zero. Within each group, prefer the
fewest eligible seats, then work ID. Rematch a tentative assignment only
if the displaced slice still gets a worker. If the planner is unavailable
or awaiting review or tests, apply these rules by hand in the existing
queue. Start authorized disjoint work immediately using confirmed capacity.
Keep messaging limits, reservations and test admission unchanged.

With a verified planner, import the [scheduling module](../tools/pipeline/domains/scheduling/queue_handoff.lua)
from the absolute `tools/pipeline/domains/scheduling/` directory under
the verified checkout. Pass the absolute checkout root to
`api = queue_handoff.create(root)` and call
[`api.turn(review, previous)`](../tools/pipeline/domains/scheduling/intake.lua).
Omit `previous` on recovery or a change of planner format. Otherwise use
only the last settled checkpoint for this stage. The helper reads the
current queue and roster and calls [`api.dispatch`](../tools/pipeline/domains/scheduling/planner.lua).
Use `api.array()` for confirmed empty lists. Use objects for `Completed`
and `HelperSlots`. Pin the queue and roster without a leading UTF-8 BOM
and preserve their original line endings. Keep pins as uppercase SHA-256.

| Review fields | What MAIN verifies |
| --- | --- |
| `Stage`, `QueuePin`, `RosterPin`, `SourceAllowed`, `Reconciled` | Match the active stage and `api.pin` of the full reviewed queue and roster texts. Confirm current source authority and actual reconciliation independently. |
| `Work`, `Released`, `Completed` | Give each slice a unique `Id` tied to its issue, exact `InputPin`, ordered `EligibleOwners`, `WritePaths` and `Requires`. Match attempt-specific release identities after the last consumer. Map completed IDs to verified input pins. Changed inputs reopen affected work. |
| `Claims`, `ReservedPaths` | Preserve pending, uncertain and confirmed claims with ID, owner, boolean `Helper` and write paths. Expand directories and resolve aliases to exact repository-relative files. Preserve other resources and holds separately. |
| `OwnerFacts`, `AvailableOwners`, `UnavailableOwners` | Record stable role, thread, availability, claim and free capacity facts. Include only confirmed free primary seats in `AvailableOwners`. |
| `HelperOnlyParents`, `HelperSlots`, `FreeHelpers` | Only with explicit user authority, allocate the net free budget once across parents after active and promised slots. Use zero for unknown capacity. A busy parent needs separate confirmation that it can supervise. List it only in `HelperOnlyParents`, never as free. |

Each `Work` row carries a [parallel decision](../tools/pipeline/domains/scheduling/parallel.lua)
in `Parallel`. Keep the original `Assignment` and accountable `Parent` stable.
The exact parent name must appear in `EligibleOwners` on at least one row
of the assignment.
Choose a qualified parent to coordinate the combined result. The assigned
writer integrates each slice under [integration ownership](#integration-ownership).
This field grants no seat or permission.
Use `Mode = "slice"` for at least two rows with distinct `Deliverable` names
and disjoint write paths. Retain claimed and completed siblings in the review.
For one indivisible or constrained row use `atomic` or `serial` with a concrete
`Reason` and a `Recheck` event. Keep `Events` cumulative. Preserve returned
`Rechecks` in the same handoff even when a proposal has no `Checkpoint`.
On recovery rebuild `Events` from observed triggers and those consumed
rechecks. A matching event or release requires a fresh decision. Resolve
holds in `Assignments`, `Unidentified` and `Deferred` without stalling
unrelated proposals.

Set `review.BatchId` to the unique stage and batch identity. Supply
`Batch` with one record per original `Assignment`, even when blocked.
Freeze that record's `BatchId` and `Inputs` with the evidence. Map every
slice ID to its original `InputPin`, using an empty object only for an
original without slices. Never recreate the map from changed work.
Bind `ScheduledPin` to reviewed evidence of parallel scheduling in this batch
and `PickupPin` to observed concurrent work on the same inputs. A pickup
digest requires a valid scheduling digest in that record. Use `false` for
verified absence and omit unknown pins. A changed batch, assignment or
slice set invalidates the evidence. Keep the original in the denominator
and report stale credit as unknown.
Compare the [coverage report](../tools/pipeline/domains/scheduling/coverage.lua)
against the full schedule before quoting a percentage. A partial inventory
cannot prove the target. MAIN or the authorized parent must invoke intake
and dispatch in an active turn. Writing queue text alone wakes no worker.

Set `HelperEligible` to boolean `true` only where a qualified helper may act under
any listed parent. Keep restricted work with its owner. Never transfer
helper capacity between parents without a new allocation. On failed pickup,
remove only a released claim, correct unavailable capacity and rematch
unclaimed work. Never replay the whole proposal.

If `Reconcile` is true or intake fails, resolve the discrepancy before
using a proposal. Review `Deferred` and, when a plan exists, `Plan.Unmatched`.
Resolve overlaps with one writer or a named predecessor. Record each actual blocker and
its release trigger. After delivery, rebuild the review with real claims.
Retain a returned settled `Checkpoint` only after recording dispositions.
A proposal is never a checkpoint. An unchanged settled plan needs no
repeat dispatch. Idle eligible capacity alongside ready work is a defect.

At every release, remaining ready work goes to available authorized helpers
in the active parent turn immediately. Reserve distinct paths and record
each actual start and return in the existing handoff. Local delegation
does not depend on cross-chat delivery. Keep restricted work with its owner.

For cross-chat assignments under explicit authority, after verification
use the [active-turn coordinator](../tools/pipeline/domains/scheduling/README.md).
MAIN submits the reviewed queue on each changed dependency and before waiting.
The coordinator records the union of `Plan.ByOwner` and `Plan.ByHelper`
as one envelope per parent. Keep the envelope and scope in the assigned
file. Wake each newly eligible parent or directly assigned helper once
through the authorized app using [Short wakes](plan/delivery.md#short-wakes).
Record delivery, observed pickup and return separately. Reconcile uncertain delivery before
another offer. Never replay a saved message. Start the assigned primary
and helper slices together, including helper-only assignments. Bind each
slice to one writer and exact paths within the parent's reservation.
The parent consolidates results from the assigned writers. Record actual
starts, failed starts and returns in that same
handoff. Reconsider freed capacity on completion or failure within authorized
refill scope. Return one combined result through the parent. Preserve
independent review and the test hold. No helper may release a run.

A proposal never proves pickup, wakes a chat or releases a test. Keep
unconfirmed delivery visible. Reconsider affected rows on the next real
change without polling helpers or waiting for the lead to relay work.
Verify the assigned thread's first matching action or dated handoff against
the exact assignment and inputs. A chat spinner alone proves nothing.
If no action appears, check delivery, role ID, root and actual dependencies
before reassignment. Never repeat delivery or take over an unresolved claim.

### Backlog coverage

Apply the [backlog limit](#backlog-limit) before selecting work.
At stage pickup or recovery, MAIN and Warden reconcile their respective
open IDs against the existing queue, including older findings outside the
latest run. Update changed rows on discovery, completion, failure, release
or user direction. Use the existing loop and records only.

- Each open ID needs a concrete next action and one current disposition.
  For active work bind the assignment to actual pickup. For ready work
  assign it now or identify the busy role's preceding job and queue order.
  For blocked work name the prerequisite, who supplies it and the event
  that permits pickup. For verification name the affected inputs and
  the next eligible evidence batch. Keep deferred items tied to a milestone.
- Check for gaps by subtracting scheduled IDs from open IDs. Resolve missing
  rows, stale predecessors, cycles and duplicate dispatches immediately.
  Report uncovered IDs explicitly. Never count a proposal as integration
  or a review awaiting evidence as active implementation.
- Dispatch all ready independent fixes together. Group overlapping edits
  by affected files, preserve distinct issue IDs and prepare the next work
  while those edits land. A busy specialist blocks only their dependencies.
  Reconsider all newly eligible successors when any predecessor releases.
- Apply [batch admission](#repair-batch-rule) across every owner and task.

### Automatic issue assignment

Apply [same-turn issue updates](#same-turn-issue-updates) to every finding,
including work outside a scheduled issue loop. During an authorized loop,
schedule each finding on discovery.
Warden derives the open list from those folders and reconciles missed
intake at the next pass. Reuse an existing ID for the same failure. MAIN dispatches
product work and Warden dispatches workflow repairs. Name one dispatcher
and accountable lead per issue and one writer per disjoint slice. Record
state, next action, reviewer and decisive check in the canonical folder.
Keep stable IDs unique across restarts and closures.

Check changes anywhere in both active sections identified in
[issue recovery](#issue-recovery), including edits to existing rows. Compare
each finding with the canonical issue folders by failure and required proof. A reservation that cites an existing issue can
also report a separate defect. For example, reducing compiler probes and
detecting incorrect compiler identities need different checks. Track both.
On recovery reconcile outstanding reservations once, then read changes only.
When a review lands, update the same ID from the actual verdict and any
successor assignment before dispatching again. Keep unresolved proof open.
Record any unmatched finding before reporting a clear pass.

Use [backlog coverage](#backlog-coverage) to schedule repairs and the
[batch rule](#repair-batch-rule) to authorize verification. Keep failures,
blocked items and verification-only rows open. Apply the page and index
transitions in [issue records](#issue-records).

Use existing stage loops and authorized messaging only. No new polling job,
automatic stage advance or implicit permission follows from an open issue.

### Workflow audit

When the user authorizes this duty, Warden uses the existing five-minute
pass to review changes across all active teams. Compare the plan with
queue transitions, assignments, test receipts and elapsed times since the
last check. Include MAIN and Warden's own overhead. Look for repeated
messages or context reads, unowned fixes, duplicate reviews, unnecessary
dependencies, idle reservations, rebuilds and tests repeated on identical
inputs. Skip unchanged records. Never request routine status copies.

Prioritize the delay holding up the next required result. Separate queue
wait, implementation, build, test and cleanup time where measurements
allow. During a swarm Warden is the single writer for the
[issue register](issues.md). Reconcile changed issue folders and operational
pointers on each pass, including low-priority and deferred work. Keep the
same ID on reservations and evidence locators. Record the next check and
its trigger in the issue folder.
Keep unverified reports open for diagnosis. If authorized, notify only
the affected owner or MAIN when action is needed. Immediately before a notice,
recheck the current assignment and pickup for that finding. If repair is already
owned and progressing, record that evidence without a duplicate request.
Send no reminders for an unchanged finding. Do not infer usage or cost from elapsed time.

Warden owns prioritization and verification. Assign implementation to
the relevant [dedicated workflow chat](team-codex.md#role-directory).
Route Bevy and SDK technical corrections through the applicable feature
owners. Warden updates the [integrated skill](../.agents/skills/wreckshop-workflow/SKILL.md)
or its relevant reference when a verified lesson changes the procedure.
Link the issue for the correction history and evidence. Keep
issue facts and history in the issue folder. Keep domain examples in `markdowns/skills/` so the consumer inventory
and receipt inputs cover them. Reserve the owner and
outputs with MAIN before edits or dispatch. With explicit user authority
for workflow delegation and messaging, Warden may originate and send
independent repairs to available qualified chats in parallel. Keep the
scope in each assigned file and use [Short wakes](plan/delivery.md#short-wakes).
Record delivery once, confirm pickup from actual work and avoid a second
dispatch by MAIN.
Use existing owners for active paths. Keep product decisions and stage
acceptance with MAIN and sensitive work with Daybreak.

Correct the cause in the affected instructions, plan, scripts, tests or
tooling. Keep related documents consistent. Prepare patches during input
freezes. Verify the affected behavior and failure case, preserve required
coverage and obtain independent review. Compare equivalent runs or count
the duplicate operations removed. Record any issue's observed result,
measurement and outstanding verification in its folder. Do not add a second monitoring loop or a stage gate.

### Live test turnaround

During source repair, use retained observations to identify the earliest
failing step. Fix the case, failure reporting and cleanup together.
For live-only behavior add the missing observation to the next required
run. Within a released batch order checks by prerequisite. Keep the original
deadline, success and refusal controls and independent acceptance. Avoid
repeating unchanged work unless it answers a specific unresolved question.

The run owner lists the exact source scope from the active pin producer in the
reservation. From source capture through final verification, all writers
including planning chats keep HEAD, index and the captured paths stable.
Documentation inside editor, SDK and tools directories counts too. Prepare
overlapping edits in the owner's ignored scratch area and apply them after
release. Continue work outside the captured inputs. Check the existing
source verification immediately before launch. Never relax the comparison
or count evidence from a changed input.

For a failed run, report the earliest failed step, time to reach it, time
spent in the failing phase when measured, and cleanup separately. Distinguish
simulation ticks from elapsed wall time. Preserve unknowns. Reuse the same
receipt across reviewers. Assign one fix owner per cause and prepare the
next independent check while that owner works.

### Build outputs and release

For the Stage 1 Windows EarlyMovement diagnostic, use **4 GiB available
physical RAM** (4,294,967,296 bytes) as the prelaunch floor. MAIN includes
this floor in the release and the operator records the measured available
bytes immediately before launch. Compare unrounded bytes, allowing equality.
This replaces the earlier 12 GiB screen. It is neither an installed-memory
requirement nor a measured peak. Report any separate capacity conflict
with its evidence. Preserve timing, process, disk and output checks.

Before admitting a job, check available memory, worker capacity and free bytes
on each output volume against the combined peak and required reserve. Record
the job's owner, revision, target, writable paths, process and device needs,
start time and release in its own handoff. Share immutable inputs. Give
concurrent writers distinct mutable outputs, caches, exports, logs, state
and ports. Serialize only overlapping writes or incompatible consumers.
An isolated Xmake slot names a data directory and its lifecycle.

Set the reviewed scope digest, stable job key, peak bytes and free floor
before allocating an isolated Xmake slot. Early success retains its slot.
An ordinary failure ends the chain and records the failure before teardown.
Use the [slot lifecycle](organization.md#validation-scope-and-recovery)
to identify the last consumer and recover interruptions with the original
scope digest after all consumers exit. Preserve reported retained and unresolved boundaries
and keep their reservation until independently reconciled.
The admission ledger tracks the primary build and counts an open slot and
its populated build path once. Reconcile known legacy output
locations before rollout and record any additional reviewed locations in
validation-lifecycle/engine-output-roots.json. Unknown or linked boundaries
hold the affected allocation for review. Recovery remains available.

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

Reserve disk space atomically for isolated builds. Account for outstanding
peaks and the largest required free-space floor on the volume. If space is
short, reuse compatible outputs, recover a verified unused build or defer
that allocation. Never evict live work. Reuse a warm build on main for
compatible checks. Record the reason,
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
