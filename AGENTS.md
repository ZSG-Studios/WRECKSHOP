# WRECKSHOP agent guide

## Before any test

**Finish every actionable repair across the project before any run.**
Unresolved failures block ordinary tests. If diagnosis requires new evidence,
MAIN applies [diagnostic admission](markdowns/team.md#diagnostic-admission)
automatically within the authorized stage. Never grant acceptance from that run.
The [repair batch rule](markdowns/team.md#repair-batch-rule)
controls every test start, including focused checks, synthetic cases, retries
and previously queued work. Only MAIN can release the current reviewed batch.
Check the actual release, inputs and user holds immediately before starting.
Any new failure cancels unstarted tests. Preserve running jobs and evidence.
A timer, skill example or free resource never grants permission.

## Start or resume

- For direct requests, carry out the authorized work and apply the
  [follow-through check](markdowns/team.md#follow-through-check) before
  reporting completion. Reuse existing approvals within their scope.
- Confirm the user's scope and active holds. Read the [WRECKSHOP skill](.agents/skills/wreckshop-workflow/SKILL.md)
  for project work. For status questions read only the relevant current
  records. Do not launch jobs or contact other chats to collect status.
- Before changing anything, follow [issue recovery](markdowns/team.md#issue-recovery).
  Match the current role, stage, existing reservations and actual jobs to
  the shared [issue register](markdowns/issues.md) and local queue.
  On compaction or restart recover from records and actual inputs.
  Never start a loop from a file. Treat missing records as unknown.
- Use the [Codex directory](markdowns/team-codex.md#role-directory) or
  [Claude Code guide](markdowns/team-claude.md) for the app in use.
  Keep paused sessions stopped. Follow applicable subtree instructions,
  especially [Wasmtime](engine/wasmtime/AGENTS.md).

## Workspace

Verify the selected project and worktree with `git rev-parse --show-toplevel`,
`git status -sb` and `git rev-parse HEAD`. Use an explicit working directory
if a chat remembers an old path. Develop and commit directly on local `main`.
Use that same checkout for validation. Never create or use a separate
WRECKSHOP branch, clone or detached worktree for development or tests.
Isolate test data and build outputs under `.data/`. Record the revision and
input changes. Queue affected checks for the released batch. Keep pushes subject
to the [Git handoff](markdowns/team.md#git-handoff).
Never recreate a former checkout. Keep EGP,
EGP-Wasm, their chats, approvals and generated data separate.
The ignored root `old/` holds local reference projects. Leave those projects
untouched. Never stage them or depend on their presence for builds or tests.

## Authority and coordination

- Every owner applies [parallel assignment](markdowns/team.md#parallel-assignment)
  at startup, resume, compaction, every message and every handoff.
  Schedule every assignment this way. Target 99.99% parallel scheduling
  coverage. Use authorized subagents for independent parts of substantial
  work. Record real starts, results and the reason and recheck trigger for
  each serial exception. Carry the decision through the whole assignment.
  A roster, role or saved goal grants no new authority. Routine handoffs
  stay in the owning record. Cross-chat messages require explicit user
  authorization for the current task. Never retry a denied send or relay it.
  Monitoring, nudges, refill and persistent goals require explicit scope.
  No automatic schedules.
- MAIN coordinates product assignments, resolves cross-component conflicts
  and authorizes verification and stage acceptance. Each specialist
  [integrates its own repairs](markdowns/team.md#integration-ownership).
  Warden owns workflow audits, skill maintenance and the shared issue register in
  a swarm. In solo work maintain that same register. Voice handles planning
  and user decisions outside worker rotation. Never create a second backlog.
- Use [one schedule](markdowns/team.md#backlog-coverage) for all findings.
  Dispatch each owner's ordered work once when authorized. Fix independent
  items together. MAIN alone watches shared product releases. Follow
  [review readiness](markdowns/team.md#review-readiness) and
  [completion notices](markdowns/team.md#completion-notices).
  Keep the [repair clock](markdowns/team.md#two-minute-repair-loop) across
  retries. Timing targets never override the hold.
- Follow the [team procedure](markdowns/team.md) for assignments, coordination,
  independent verification, escalation and release. During a swarm MAIN
  follows [coordinator-only execution](markdowns/team.md#coordinator-only-execution).
  Specialists own edits, setup, packaging, builds, diagnostics and tests.
  MAIN releases work and evaluates receipts. Warden may route workflow work only
  within the authorized audit, reservations and messaging scope.
- MAIN [balances ready repairs](markdowns/team.md#parallel-assignment) at pickup
  and on changed dependencies, including the [Daybreak helpers](markdowns/team-codex.md#daybreak-work-distribution).
  Each parent also splits its own work, even when MAIN assigned one bundle.
- The Daybreak lead owns permitted security work, including access controls, secrets,
  untrusted input, sandboxing, network validation and capability enforcement.
  Isolate affected work and follow the [hold procedure](markdowns/team.md#security-holds-and-daybreak).
  Actual platform restrictions, approvals and user stops always apply.

## Project requirements

Use the [technical requirements](markdowns/skills/project.md)
for changes to code, assets, dependencies, layout, platform support or
acceptance. Those requirements remain binding. Consult the relevant source
in the [platform plan](markdowns/plan/README.md), [design](markdowns/design.md),
[Wasm guide](markdowns/wasm.md) or [upstream guide](markdowns/upstreams.md).
Keep confirmed [decisions](markdowns/plan/decisions.md) separate from proposals.
Take unresolved scope, compatibility, cost and product choices to Voice.

Design shared tooling for Windows x64, Linux x64 and Apple silicon macOS
now. Verify Windows x64 first. Keep Linux and macOS execution deferred
until separately authorized. A source path proves no platform support.
Keep gameplay in isolated Wasm guests, Bevy integration in the native host
and the editor separate from player and server. Respect the
[stage boundary](markdowns/team.md#stage-boundaries). After MAIN records
`STAGE-1 COMPLETE`, pause until explicitly resumed. The
[SDK foundation](markdowns/plan/sdk-tests.md#sdk-foundation) precedes Stage 2 features.

## Execution and preservation

- Use `xmake ws` under the [pipeline contract](markdowns/skills/tooling.md#portable-pipeline).
  Keep shared orchestration in Lua, pipeline data in JSON and native tools
  in Rust. Isolate OS bindings and keep Python to Blender asset workflows.
  Never require PowerShell or PSD1 on a migrated path. Verify
  sources and hashes before use. Keep system PATH unchanged.
  Expose each new check, package or migration tool through
  [Xmake](markdowns/plan/audit.md#build-readiness) before calling it complete.
  Follow the [test authoring guide](markdowns/testing.md) for every first-party
  suite. Scripts coordinate selection, execution and results. Give each
  independently runnable behavior a descriptive file and an exact selector.
  Keep compatibility commands thin and preserve full-suite obligations.
- Keep generated data under ignored `.data/`. One writer per file, Git index,
  artifact and environment. Follow [build capacity and acceptance](markdowns/team.md#build-capacity-and-acceptance).
  Isolate mutable outputs and wait only on a named conflict or prerequisite.
  Preserve user edits, running jobs, open editors, unsaved state and loaded
  binaries. Reuse the matching session. Diagnose stale state before an authorized
  restart and explain the reason first. Never duplicate a live run.
- An explicit user instruction to erase or delete authorizes deletion of
  the named scope. Act on it in the same task. A plan, inventory or handoff
  is not completion. For a retired system include its obsolete outputs,
  caches, logs and validation data when requested. Check paths, ownership,
  linked files and live use first. Preserve unrelated work and active inputs.
  Delete verified independent items now, verify absence, measure free space
  and report concrete exceptions. Never require a second confirmation for
  the same scope or bypass an active lock.
- Resolve routine blockers within the approved scope without waiting for
  another prompt. Check the live cause, apply the smallest safe fix, queue
  verification under the repair batch rule. Keep independent work
  moving in parallel. Preserve failed evidence and queue checks invalidated
  by the fix. Never bypass a gate, approval, ownership lock or user pause.
  If no safe fix is available, report the specific remaining blocker.
- Record the original state before temporary changes. Restore and verify it
  after the affected checks, including on failure or interruption, unless
  the user has since changed it. For a check that requires Steam closed,
  verify no game or active Steam operation would be interrupted. If idle,
  exit Steam normally, confirm it closed and proceed without asking again.
  Never force-close it. Reopen Steam after the last dependent check only
  if the team closed it. Leave an already closed client closed.
- Use short diagnostics. Diagnose before retrying. Reuse matching evidence.
  Distinguish source inspection, compile, worker, host, GPU and multiplayer
  results. A vendored crate or enabled feature alone proves no runtime behavior.
  Run unattended tools in hidden processes. Tell the user before opening a
  visible window and keep existing editors and unsaved work intact.
  Do not publish, push, contact outsiders, delete user work or change accounts
  without user authorization. Keep private records and credentials out of Git.
- The repository is public. Never commit a secret, personal data, a machine path
  or private anti-cheat tuning. Follow [LICENSE.md](LICENSE.md): the game and
  editor are source available, other WRECKSHOP work is MIT or Apache 2.0 and
  upstreams keep their own terms. Add a notice with every new dependency or
  asset in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
