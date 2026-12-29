---
name: wreckshop-workflow
description: Use for WRECKSHOP changes, Bevy integration, Wasm SDK work, Windows tooling, verification, backlog coordination and workflow audits. Load only the reference relevant to the task.
---

# WRECKSHOP

Read the [project guide](../../../AGENTS.md) and respect the active user scope.
For a status question, read the latest relevant handoff and original result.
State what is implemented, what is proven and what is unknown. Stop there.

## Choose the work

| Task | Read only as needed |
| --- | --- |
| Architecture, product constraints, layout, art or platform decisions | [Project requirements](../../../markdowns/skills/project.md) |
| Schedule, ECS, presentation or GPU evidence | [Bevy](../../../markdowns/skills/bevy.md) |
| Guest contracts, payloads, starter APIs or language parity | [SDK](../../../markdowns/skills/sdk.md) |
| Windows setup, Xmake, compiler cache or role publication | [Tooling](../../../markdowns/skills/tooling.md) |
| Case selection, failure diagnosis, replay or evidence | [Validation](../../../markdowns/skills/validation.md) |
| Dispatch, review, recovery or process repair | [Team procedure](../../../markdowns/team.md#repair-batch-rule) |

## Work from one backlog

1. On pickup or resume reconcile the [open register](../../../markdowns/issues.md)
   with the current assignment, user holds and actual changed inputs.
   Use both sections of the local queue. Recover missing state through
   [issue recovery](../../../markdowns/team.md#issue-recovery). Maintain no parallel list.
2. MAIN applies [parallel assignment](../../../markdowns/team.md#parallel-assignment)
   on pickup and before waiting. Match changed capacity and released inputs
   to unclaimed work and verify actual pickup. Apply
   [batch admission](../../../markdowns/team.md#repair-batch-rule).
   Group ready corrections by affected files and dependency. Each authorized
   owner gets their ordered work once. Work through independent items in
   parallel. Record blocked items with the exact prerequisite and supplier.
   A shared writer release makes edits eligible. It never authorizes a test.
3. Use existing evidence and inspect source while held. MAIN alone watches
   shared product releases. End preparation turns once useful work is done.
   Reuse the same handoff across retries. Warden audits changed records only
   under the [authorized procedure](../../../markdowns/team.md#workflow-audit).
4. Before any run require a current MAIN release, zero actionable repairs
   project-wide, unchanged inputs and no hold. With unresolved failures,
   MAIN applies [diagnostic admission](../../../markdowns/team.md#diagnostic-admission)
   before waiting. Ordinary verification still requires zero remaining repairs.
   Every command and
   exercise in the references is conditional on its applicable authorization.
   Bundle compatible checks. On failure preserve running jobs, withdraw
   unstarted tests and record all findings. Review results together once.
5. Record the integrated change, independent evidence and remaining gaps in
   the owning handoff. A source patch cannot establish a live pass.

## Maintain this skill

Warden owns skill upkeep. Change the shared procedure once and reference
it here. Put domain details only in the relevant reference. Preserve release
history outside the skill. Inspect callers, relative links and examples at
source review. Include the official skill validator and a representative
workflow check in the next eligible batch when this skill changes.
