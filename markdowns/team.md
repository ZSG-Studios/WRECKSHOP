# WRECKSHOP team procedure

Apply [AGENTS.md](../AGENTS.md) first. This describes how to run an authorized
swarm. Installing the files starts nothing. The [repair batch rule](#repair-batch-rule)
governs every test start, including examples, released handoffs and retries.
Use the [project skill](../.agents/skills/wreckshop-workflow/SKILL.md) to find technical guidance.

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
[role directory](team-codex.md#role-directory) for the specific owner.
Specialists take the assigned part of a lead's area, with a single writer
for shared files. Give the reviewer the owner's evidence and the independent
expected cases. Start another build only when the inputs or required
verification differ.

| Owner | Responsibility |
| --- | --- |
| MAIN | Architecture, scope, integration decisions, queue and acceptance |
| Voice | Voice-mode planning with the user, decisions and open questions |
| Warden | Check MAIN, audit and repair authorized workflows, handle assigned Git checkpoints |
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
| Warden.md | Warden | UTC pass, elapsed interval, coverage, exceptions, workflow reservations and release, mutual health |
| Execution/Warden-ledger.md | Warden | Task, observed turn, delivery, pickup or restriction |
| Execution/<task-id>.md | Assigned worker | Changes, evidence paths, result and gaps |

## Assign and verify

1. MAIN coordinates product assignments. Warden coordinates workflow repairs
   within the [authorized audit](#workflow-audit) and MAIN's reservations.
   The coordinating owner gives each task a unique ID, objective, owner, input
   revision and local changes, prerequisites, allowed files and outputs,
   risk decision, command or
   check, expected result, reviewer and stop condition. Reserve write paths
   before dispatch. Name the integration writer and the owner of the final test.
   Give shared declarations one writer. Review producers, consumers and
   registration together against the integrated source.
2. Start independent work together when authorized. Prepare tests, review and
   the next step during builds. Reserve only the resources each step uses.
   Hand off running work by process or job ID and exact inputs. Agree on a
   [release record](#release-and-pickup) before the producer starts.
3. Record READY, SENT and WORKING separately. Require a matching new turn and
   evidence of pickup against the assignment. A queued message, active chat
   title or old reply is insufficient. Record unknown status if inaccessible.
4. Workers stay inside their assignment. Report FIXING, BLOCKED, FAILED or
   READY FOR REVIEW with evidence. Identify the missing input, provider and
   recheck trigger. Flag NEED_NEXT near the end of an authorized chain. Leave
   the result in the owning chat and record. Release completed writer reservations; keep inputs and artifacts reserved for any remaining consumers.
5. The coordinating owner reads each assigned result and verifies pickup and
   evidence. Return failures with the observed error. Reconcile changed inputs,
   mark affected results SUPERSEDED and verify the integrated revision.
   Warden records workflow verification and release; MAIN alone accepts product
   results and stages. Reuse the same handoff instead of requesting a second report.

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
[`Get-HandoffPin`](../tools/workflow/queue-handoff.ps1) on their text.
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
   [handoff helper](../tools/workflow/queue-handoff.ps1) compares both
   queue sections and prerequisite evidence. It cannot assign, approve,
   launch or release work. Record changes once.

4. Record first failure, integrated edit and focused verdict UTC times in
   the existing handoff with issue, owner, affected inputs and evidence.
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
  [the results directory](plan/results/). Check the full outgoing history
  before any authorized public push.
- Once all required checks and the authorized Git handoff are verified, MAIN
  records the accepted revision, releases reservations and reports the result.
  Stop new assignments and pause the requested goals. On explicit resume,
  reconcile the repository and evidence first. Continue an interrupted stage
  or start the next one after the recorded acceptance. A local queue alone
  cannot start work or grant permission.

## Completion notices

Use MAIN's existing observations. For each finished turn, match the
assignment to its final reply and evidence before reusing the owner.
Check the previous turn even when the same chat already started another.
Record its outcome and any remaining step in the existing local handoff.
Report the chat name, what changed and what passed or failed at the first
available user update. Group simultaneous finishes with one line per chat.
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

1. Record the run, needed evidence, distinct question, owner and reviewer
   in the existing queue. A future assignment is dormant. It holds no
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

## Continuous loop when requested

- MAIN acts on completion and failure immediately. The **once per live
  minute** reconciliation catches missing events. MAIN alone checks core
  product turns against assignments. Use bounded completion waits for
  active dependencies inside the existing loop. Do not sleep through
  a ready handoff or start a second roster scan.
  MAIN reads routine worker results from their records. Do not copy worker
  messages, logs or reports to Warden.
- **Every 150 seconds** Warden checks MAIN's progress and latest queue
  exceptions. Skip roster scans. Inspect a worker only for a specific
  bottleneck, missed pickup, stall or assigned handoff, and only as far as needed
  to resolve it. Record actual UTC times, elapsed intervals and gaps.
  Check once after a delay. Never invent missed passes.
- During authorized refill, prepare useful follow-ups before completion.
  As soon as an owner finishes, route the next independent task or record the
  specific constraint. Separate working, fixing, waiting for pickup, ready,
  blocked, failed, held and free owners. A terminal turn is available for new
  compatible work after its reservations and any continuing jobs are reconciled.
  Keep artifact and input reservations until their last consumer releases them.
  Do not create busywork or let a single build lock stop unrelated progress.
- For product work, Warden may deliver only an exact READY entry delegated by MAIN
  to the named idle owner with user authorization for messaging. Recheck scope,
   prerequisites, current turn, holds and reservations immediately before sending.
  Log the delivery ID once and verify pickup. MAIN must not also send it.
  Warden cannot change product scope, reassign active work or accept results.
- MAIN consolidates worker gaps lasting a minute. Warden records exceptions
  on its own interval. If nudges and messaging
  are authorized, send one actionable request to MAIN for missed routing or to
  an idle owner for unfinished assigned work. Deduplicate by task and observed
  state. Never interrupt active work, wake completed work without new scope,
  retry a denial or send routine reports. Record restrictions locally.
- **Every five minutes** each checks its own goal during its normal pass.
  MAIN checks Warden's last observation. Reuse Warden's existing MAIN check.
  If both sessions stop, no live checks run. Do not schedule
  substitutes. On return reconcile turns, jobs, revisions and evidence first.
  Never reset goals or override user pauses, budget limits, actual platform
  restrictions or Daybreak's scoped security holds. A consumer referral does
  not stop Daybreak's independent assessment or permitted work.
- End at the agreed stop condition. Record remaining gaps and release owned
  reservations. Report the feature, verified result, remaining work and blocker.

## Build capacity and acceptance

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

### Issue recovery

On startup, context recovery or a handoff, identify the current role in
the [directory](team-codex.md#role-directory). Check the latest user scope,
stage boundary, pauses and limits. Read the [open list](issues.md), current
queue section, reservations and the relevant owner's latest result.
Match each assigned issue to the actual turn, running job, file changes
and evidence before continuing. A missing chat summary, stale timestamp
or application exit does not establish whether a task finished.

Use the same chats. If local records are missing, reconstruct the minimum
needed state from the open list, verified project chats, source and receipts.
Do not duplicate an active assignment or assume an old authorization is
still active. On an authorized resume, continue from the first incomplete
step. A closed app may interrupt execution. Do not count missed passes.

### Repair batch rule

This standing user decision governs every test start, including retries,
individual cases, synthetic checks and jobs already queued. It supersedes
immediate retest instructions throughout the plan and skills. No timing
target, prior approval, file release or restart overrides it.

Use the [issue register](issues.md) as the single work list. Apply
[parallel assignment](#parallel-assignment) before dispatch. Divide one batch by
responsibility and send each needed owner their whole ordered list once
under existing messaging authority. Include dependencies and expected
evidence. Owners work through ready items without returning for a new
assignment per row. Append changes to the same record. No repeated
broadcasts, status requests, acknowledgements or full-register rereads.
Interrupt only for a material change, failure, conflict or user stop.

Review the combined source once before release. Collect results into
one batch record and audit the complete results together once, preserving
independent reviewers and each case's verdict. Reuse matching checks.
Report a failure immediately to stop further starts without initiating
another review cycle per command. On the next batch review only changes
and affected dependencies. Use the existing loop for exceptions only.

1. **Clear the repair backlog.** Reconcile all open findings and incoming
   failures with the current queue and owner records. Unknown status, missing
   owners, blocked fixes, failed prerequisites, proposals, outstanding edits
   and unreviewed corrections all count as remaining work. Schedule every
   item. Start independent corrections together. Use existing evidence and
   source review while tests are held. Do not add a separate polling loop.
2. **Review the combined change.** MAIN records one dated batch in the
   existing queue with the input revision and changes, every open ID, its
   disposition, independent review evidence, remaining repair count and
   expected checks. Only integrated, reviewed fixes awaiting execution
   and genuine evidence-only obligations with no remaining correction
   can enter verification. Keep these issues open until proved. A known
   failure cannot be relabeled as missing proof to get past the hold.
3. **Start only at zero.** For ordinary verification MAIN records zero remaining repairs and the
   eligible batch. Immediately before each invocation, the operator checks
   that record, current inputs, latest findings and user holds. Missing,
   stale or conflicting evidence means no start. Combine compatible cases,
   reuse identical inputs and run independent suites together. Preserve
   dependencies, distinct verdicts and all required acceptance checks.
   If the only unresolved failures require fresh observations, apply
   [diagnostic admission](#diagnostic-admission) instead of ordinary verification.
4. **Feed failures back.** A predeclared negative control passes only when
   the expected refusal and unchanged state are observed. A different refusal,
   absent evidence or unexpected acceptance fails the control. For a
   deliberately faulty fixture, require the precise predeclared discrepancy.
   On any new defect or failed check, invalidate
   the release immediately and withdraw every unstarted test. Preserve
   running jobs and collect all their results. Add every distinct failure
   to the backlog. Reconcile the entire batch before another release.
   No isolated retry. Warden audits release and start times in its existing
   pass, recording any premature start separately.

### Diagnostic admission

On pickup, each release and before waiting, MAIN applies this decision
in the existing authorized stage loop. It replaces requests for a routine
one-off diagnostic exception. Keep one register and one combined review.

1. **Repair first.** If any fix can be made from source or retained evidence,
   schedule it now. Any pending edit, missing instrumentation, blocked fix,
   unknown disposition, missing review or unresolved prerequisite keeps
   all runs stopped. Reuse recorded evidence wherever possible.
2. **Classify unresolved failures explicitly.** For each one, the owner
   and independent reviewer must agree on the exact missing observation,
   why existing records cannot answer it, the competing explanations and
   how each outcome changes the repair. Verify the capture path is present.
   Keep the failure open and counted separately from completed repairs.
3. **Release once.** With zero actionable repairs across the project and
   every remaining failure classified above, MAIN automatically records a
   diagnostic-only release in the existing queue. Bind the finding IDs,
   input revision, owners, minimum necessary commands, expected evidence
   and stop conditions. Group compatible captures. No broad suites, stage
   advancement or automatic retries. All existing scope, approvals, user
   stops and immediate prestart checks apply. A previous release is never reused.
4. **Consume once.** Close the diagnostic release on completion or first
   failure. Cancel unstarted work on any new failure or invalidated input.
   Review captured records together, route every actionable finding and
   repair missing capture evidence before another attempt. Never repeat
   an unchanged inconclusive run. Diagnostic results cannot close an issue,
   count as a passing test or replace the ordinary zero-repair release.

### Parallel assignment

At the start of each existing authorized MAIN turn and before waiting,
read changed queue sections, roster, owner claims and producer releases.
Include roster text, stable owner facts (role, thread, availability, current
claim) and release facts (predecessor, released paths, evidence identity)
in `Get-HandoffView`. On first pickup or `Reconcile`, reconcile the full
schedule. On `Rebalance`, rematch affected bundles before waiting. If facts
are missing, resolve the affected rows from source. Never infer availability
from silence. Ignore cosmetic updates and unchanged facts. No extra timer.

On authorized pickup, then on changed availability, evidence or release,
MAIN rebalances unclaimed work in the existing queue. Preserve claims.
Split by actual prerequisites and write conflicts. Keep a shared file with
one writer and separate independent preparation. A common issue, lead,
reviewer or test hold alone never serializes permitted source repairs.
Use the [Daybreak split](team-codex.md#daybreak-work-distribution).

For ready, mutually independent bundles use
[`Get-ParallelWorkPlan`](../tools/workflow/queue-handoff.ps1) with reviewed
`Work` rows (unique `Id`, ordered `EligibleOwners`) and the confirmed free
`AvailableOwners`. Exclude reserved resources and blocked steps first.
Match scarce skills first and move tentative choices to alternatives to
fill the most independent assignments. Apply the same rule manually until
the helper is verified. Record each unmatched bundle with its actual
predecessor and release event or missing qualification. An idle eligible
owner alongside unassigned independent work is a scheduling defect.

MAIN folds choices into one dispatch per owner under existing authority.
A proposal never proves pickup, wakes a chat or releases a test. Keep
unconfirmed delivery visible. Reconsider affected rows on the next real
change without polling helpers or waiting for the lead to relay work.
Verify the assigned thread's first matching action or dated handoff against
the exact assignment and inputs. A chat spinner alone proves nothing.
If no action appears, check delivery, role ID, root and actual dependencies
before reassignment. Never repeat delivery or take over an unresolved claim.

### Backlog coverage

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

During a user-authorized issue loop, schedule every finding on discovery.
The reporting owner records it at once in the existing handoff. Warden
merges it into the open list on receipt and reconciles missed intake at
the next pass. Reuse an existing ID for the same failure. MAIN dispatches
product work and Warden dispatches workflow repairs. One dispatcher and
one implementation owner per issue. Record the responsible role, current
state, next action, reviewer and decisive check. Use local records for
private details. Keep stable IDs unique across restarts and closures.

Check both new reservations at the top of the active stage and appended
assignments. Compare each finding with the open list and closure ledger by
failure and required proof. A reservation that cites an existing issue can
also report a separate defect. For example, reducing compiler probes and
detecting incorrect compiler identities need different checks. Track both.
On recovery reconcile outstanding reservations once, then read changes only.
Record any unmatched finding before reporting a clear pass.

Use [backlog coverage](#backlog-coverage) to schedule repairs and the
[batch rule](#repair-batch-rule) to authorize verification. Keep failures,
blocked items and verification-only rows open. Warden closes only after
integration and independent proof. Preserve the ID, revision, correction
and evidence in the existing ledger or result, with a non-sensitive
reference for durable decisions. Reopen recurrences under the original ID.

Use existing stage loops and authorized messaging only. No new polling job,
automatic stage advance or implicit permission follows from an open issue.

### Workflow audit

When the user authorizes this duty, Warden uses the existing 150-second
pass to review changes across all active teams. Compare the plan with
queue transitions, assignments, test receipts and elapsed times since the
last check. Include MAIN and Warden's own overhead. Look for repeated
messages or context reads, unowned fixes, duplicate reviews, unnecessary
dependencies, idle reservations, rebuilds and tests repeated on identical
inputs. Skip unchanged records. Never request routine status copies.

Prioritize the delay holding up the next required result. Separate queue
wait, implementation, build, test and cleanup time where measurements
allow. During a swarm Warden is the single writer for the
[issue register](issues.md). Reconcile new findings in changed handoffs
on every pass, including low-priority and deferred work. Use the same ID
in the local ledger for private evidence, reservations and the next check.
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
Keep domain examples in `markdowns/skills/` so the consumer inventory
and receipt inputs cover them. Reserve the owner and
outputs with MAIN before edits or dispatch. With explicit user authority
for workflow delegation and messaging, Warden may originate and send
independent repairs to available qualified chats in parallel. Record
each delivery once, confirm pickup and avoid any second dispatch by MAIN.
Use existing owners for active paths. Keep product decisions and stage
acceptance with MAIN and sensitive work with Daybreak.

Correct the cause in the affected instructions, plan, scripts, tests or
tooling. Keep related documents consistent. Prepare patches during input
freezes. Verify the affected behavior and failure case, preserve required
coverage and obtain independent review. Compare equivalent runs or count
the duplicate operations removed. Record the observed result or outstanding
verification. Do not add a second monitoring loop or a stage gate.

### Live test turnaround

During source repair, use retained observations to identify the earliest
failing step. Fix the case, failure reporting and cleanup together.
For live-only behavior add the missing observation to the next required
run. Within a released batch order checks by prerequisite. Keep the original
deadline, success and refusal controls and independent acceptance. Avoid
repeating unchanged work unless it answers a specific unresolved question.

The run owner lists the [source scope](../tools/live/pins.ps1) in the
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
Use --last-consumer on the final planned command. For an interruption,
confirm all consumers have exited before using --recover-slot with the
original scope digest. Preserve reported retained and unresolved boundaries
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
