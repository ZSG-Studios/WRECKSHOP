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

For public issue work, start in place on the verified primary checkout.
Read the project guide, find the assigned issue in the derived register, and
use its canonical overview and assigned phase. The versioned files provide
the context without chat memory, roster IDs or a paired session. Use local
roles and operational records when available. For a transfer, follow the
existing pairing and pickup procedure.

Follow [Same-turn issue updates](team.md#same-turn-issue-updates) and the
[public Codex command reference](../tools/workflow/main/README.md#start-from-a-clean-checkout-as-codex).
Use the approved local workflow CLI with `codex issue-start` for the exact
issue and phase. Record substantive work in the returned phase file, then
use `codex issue-finish` with the same issue, phase and returned baseline.
The commands check the issue record. Existing authority governs execution,
release, transfer and closure.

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
stay immutable and the current UTC day is provisional. No timer is needed.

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

## Recover local roles

Follow [Recover on another PC](plan/delivery.md#recover-on-another-pc).
Recover assigned work and review duties from the versioned records. When
team restoration is authorized, match surviving chats by project and role,
then recreate only missing roles. Recreate Watchdog as a separate control
within the 16 base roles and outside ordinary worker rotation. Keep existing controls and
reservations, and preserve pauses. A restored role grants no monitoring,
assignment or execution authority.

## Role directory

Use the [16 base roles and temporary specialists](plan/delivery.md#base-team-and-specialist-chats).
Base chats use `WRECKSHOP · <role>`. Use the exact role name below as its
queue key. Watchdog and Warden remain distinct base controls outside
ordinary worker rotation. The temporary specialist limit is 16.

In the ignored local roster, keep the two four-column tables below. The
thread values shown here are placeholders. In actual rows, enclose each
thread ID in backticks and use the exact title and owner spelling.

    ## Codex threads

    | Chat | Thread ID | Model | Checkout |
    | --- | --- | --- | --- |
    | WRECKSHOP · Engine | `example-base-thread` | configured model | verified checkout |

    ## Temporary specialists

    | Chat | Thread ID | State | Owner |
    | --- | --- | --- | --- |
    | WRECKSHOP · WS-123 · Review | `example-specialist-thread` | active | Engine |
    | WRECKSHOP · Archive admission · Metadata review | `-` | reserved | QA Evidence |

Use `WRECKSHOP · <issue ID> · <task>` for a specialist title. For work
without an issue, use the assignment key in place of the issue ID. The
specialist's queue key is the exact `<issue ID or assignment key> · <task>`
suffix. Keep that key stable through pickup, retirement and authorized
restoration. The owner is one of the exact base roles below. Keys and thread
IDs must be unique across these tables, including case variants.

All `reserved`, `starting`, `active`, `paused` and `retiring` specialist
rows consume a slot. Use the backticked `-` placeholder only in `reserved`
or `starting` while the thread binding is pending. Only `active` specialists
resolve for dispatch. Verify the project, actual thread, checkout, branch,
model and current turn before assignment. Preserve ownership until the
exact destination picks up the work.

Record the Permanent and Rotating project mapping and any archived display
title outside both tables. Base bindings belong to Permanent and specialist
bindings to Rotating. Both entries share the same checkout and roster.
Keep live IDs and machine paths in local records. Consult [Sidebar
dividers](#sidebar-dividers) for project reconciliation.

Apply [chat archive labels](team.md#chat-archive-labels) to the display title.
Keep the unprefixed key in the `retiring` row until MAIN confirms the chat
is archived and absent from the active list. Then remove the row and free
the slot. Keep historical copies outside the parsed tables. To restore a
specialist, reserve a slot, verify the original thread and project, restore
the unprefixed title and confirm the binding before marking it `active`.

On a clean checkout, recover issue work from the versioned issue folder.
When roster recovery is authorized, use the role directory and local project
mapping to reconcile existing bindings, then restore only the missing
authorized roles. Match the verified current binding even when an older
chat with the same role is visible. Public issue work can proceed without
local roster IDs under its own authority.

| Team | Role | Primary responsibility |
| --- | --- | --- |
| Base | MAIN | Scope, priorities, reservations, release and stage acceptance |
| Base | Voice | User decisions, plan and rule edits, progress answers |
| Base | Warden | Workflow quality, independent closure checks, index and authorized Git sync |
| Base | Watchdog | Changed assignments, missed pickups, authorized transfers and stale pointers |
| Base | Daybreak Lead | Decisions for the protected scope and its holds |
| Base | Daybreak Startup | Startup, selection and connection checks |
| Base | Daybreak Recovery | Worker lifecycle, interruption and cleanup |
| Base | Daybreak Evidence | Session timing, observations and retained results |
| Base | Engine | Shared runtime, world, physics and upstream integration |
| Base | Gameplay | Server, networking, simulation, experiences and game rules |
| Base | Client & Studio | Client, rendering, editor, Foundry and art integration |
| Base | Creator SDK | Contracts, language bindings, runtimes and guest examples |
| Base | Build & Tooling | Setup, dependencies, packaging, scheduling and build reproducibility |
| Base | QA Infrastructure | Test design, discovery, runners, engine suites and regressions |
| Base | QA Evidence | Independent result checks, performance measurements and coverage |
| Base | QA Release | Release verification, live sessions and final checks |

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

Temporary workflow specialists support the base team when authorized. Warden routes and
checks assigned repairs within the authorized audit and MAIN's reservations.
Keep them out of routine core product assignments and roster polling.
Use the same project chats for later assignments. A completed handoff
does not require an idle chat to keep running.

### Sidebar dividers

Use two local Codex project entries named WRECKSHOP, both linked to the
same checkout on local `main`. Reuse the entries on recovery. Match each
by sidebar section and distinct local project ID, then verify the shared
Git root. A title or directory alone cannot distinguish these entries.

- **━━ Permanent · WRECKSHOP** holds the base team's project entry.
  Preserve the four existing pins.
- **━━ Rotating · WRECKSHOP** holds the second project entry even when
  empty. MAIN creates or restores temporary specialists in this entry,
  verifies their binding and checks removal after archiving.
- **Old WRECKSHOP** holds historical chats restored for reference only.

Keep one roster, queue and 16-slot specialist limit across both entries.
A sidebar move alone never starts work, changes ownership or frees a slot.

### Daybreak work distribution

At pickup MAIN reconciles Daybreak Lead, Daybreak Startup, Daybreak Recovery
and Daybreak Evidence by exact project and title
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
