---
name: wreckshop-workflow
description: Use for WRECKSHOP changes, Bevy integration, Wasm SDK work, portable Xmake tooling, verification, backlog coordination and workflow audits. Load only the reference relevant to the task.
---

# WRECKSHOP

Read the [project guide](../../../AGENTS.md) and respect the active user scope.
For an issue status question, read the owning issue overview and the relevant
repair, review and verification evidence. Check operational authority and
original results where needed.
For status alone, answer the requested question and stop there. For action
requests apply the [follow-through check](../../../markdowns/team.md#follow-through-check)
and continue through the authorized outcome.

For every assignment wake, including non-issue work, use
[Short wakes](../../../markdowns/plan/delivery.md#short-wakes). Read the
assigned file and, on resume, only its changed inputs. Reuse verified
unchanged inputs. Keep the task body in the assigned file and avoid duplicate
reads and status pings. Recheck the exact MAIN release and invocation
requirements before any run.

## Choose the work

| Task | Read only as needed |
| --- | --- |
| Architecture, product constraints, layout, art or platform decisions | [Project requirements](../../../markdowns/skills/project.md) |
| Schedule, ECS, presentation or GPU evidence | [Bevy](../../../markdowns/skills/bevy.md) |
| Guest contracts, payloads, starter APIs or language parity | [SDK](../../../markdowns/skills/sdk.md) |
| Xmake ws, Lua and JSON, native tools, host backends, setup or publication | [Portable pipeline](../../../markdowns/skills/tooling.md#portable-pipeline) |
| Adding a test, locating a failing case or splitting a suite | [Test authoring guide](../../../markdowns/testing.md) |
| Case selection, failure diagnosis, replay or evidence | [Validation](../../../markdowns/skills/validation.md) |
| Dispatch, review, recovery or process repair | [Team procedure](../../../markdowns/team.md#repair-batch-rule) |

## Work from one backlog

1. Follow [issue recovery](../../../markdowns/team.md#issue-recovery) on pickup
   or resume. Use the [derived issue register](../../../markdowns/issues.md)
   to find the assigned `markdowns/issues/WS-###/README.md`. Recover issue
   facts from that folder and use operational records for authority and pointers.
   Apply the [backlog limit](../../../markdowns/team.md#backlog-limit)
   on each change. At 16 or more unresolved issues in the authorized stage,
   stop unrelated work until that stage reaches zero. Count issues awaiting
   proof. Keep future-stage issues visible and deferred in the same register.
   Follow the [verification order](../../../markdowns/team.md#verification-order)
   and reuse matching proof. After an affected multiplayer repair, default to
   the full Windows multiplayer suite under the
   [multiplayer repair loop](../../../markdowns/team.md#multiplayer-repair-loop).
   Run a separate focused check only for a direct prerequisite or evidence
   the suite cannot supply.
2. Every owner follows [parallel assignment](../../../markdowns/team.md#parallel-assignment)
   on startup, resume, compaction, each message and handoff. Schedule all
   assignments through that rule. Split independent work immediately and
   use authorized subagents on substantial tasks even under one parent.
   Verify pickup and record serial reasons and recheck triggers. Follow
   [integration ownership](../../../markdowns/team.md#integration-ownership)
   so each specialist lands its own changes before the parent combines results.
   MAIN matches manually when the planner is unverified. Apply
   [coordinator-only execution](../../../markdowns/team.md#coordinator-only-execution)
   to each command. Record the operator and pickup for each release. Use a
   separate specialist unless the user directly assigns that command to MAIN.
3. While held, inspect source and retained evidence. MAIN alone watches
   product releases. Apply [review readiness](../../../markdowns/team.md#review-readiness)
   for evidence-only preparation. Keep every actionable repair assigned
   through [repair checkoff](../../../markdowns/team.md#repair-checkoff).
   Reassign incomplete returns in the same pass. Warden follows the
   [authorized audit](../../../markdowns/team.md#workflow-audit).
   During authorized monitoring, use the [Watchdog procedure](../../../markdowns/team.md#continuous-loop-when-requested)
   for change-only working-set pointers, revisions, intake, pickups and receipt
   reconciliation. Apply only exact preauthorized transfers and confirm
   destination pickup before retiring the old entry. Unload superseded or
   verified closed entries and flag index or archive changes to Warden.
   Preserve canonical folders and original evidence. MAIN retains execution
   and release authority. Warden retains closure and the Git handoff.
4. Every test invocation, including examples, follows the [repair batch rule](../../../markdowns/team.md#repair-batch-rule).
   Check each start separately. MAIN releases every reviewed, ready independent
   check in the same scheduling pass. Group checks only by shared inputs and
   dependencies. For missing observations use
   [diagnostic capture](../../../markdowns/team.md#diagnostic-admission).
   Diagnostics earn no pass. Follow [resume after a failure](../../../markdowns/team.md#resume-after-a-failure).
   Preserve the original evidence, running jobs and independent releases.
   Pause only dependent unstarted checks. Review the owner's repair, recheck
   the release and holds, and retry only failed or invalidated checks.
   Reuse matching passes and resume pending successors as their proof clears.
5. Record issue facts and history only in the owning issue folder. Keep the
   overview sufficient to resume, with dated evidence in `repair.md`, `review.md`
   and `verification.md`. Record exact input identity, reviewer, scope, actual
   results and any changed bytes, superseded evidence or missing proof.
   An open overview carries the next decisive check and its release trigger.
   Preserve raw evidence and authorizations and use operational pointers outside
   the folder. A source patch cannot establish a live pass. Warden derives the
   register from the authoritative overviews.
6. Follow the [daily issue archive contract](../../../AGENTS.md#daily-issue-archives)
   for closure, UTC backfill and reopening. Use verified closure days or an
   explicit first archive admission day when the historical day is Unknown.
   Keep canonical folders readable and finished-day snapshots immutable.
   Archive only verified public issue text and check the archive and derived
   index before authorized publication. Run the existing offline workflow
   commands only under an explicit release.

## Maintain this skill

Warden owns skill upkeep. Change the shared procedure once and reference
it here. Put domain details only in the relevant reference. Preserve release
history outside the skill. Inspect callers, relative links and examples at
source review. Include the official skill validator and a representative
workflow check in the next eligible batch when this skill changes.
