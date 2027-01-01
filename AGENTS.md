# WRECKSHOP agent guide

## Before any test

**Prioritize running ready tests and checking off verified fixes.** At each
handoff apply [verification order](markdowns/team.md#verification-order).
Use matching evidence immediately. Otherwise MAIN releases each reviewed,
eligible check and its operator starts it in the same scheduling pass.
Keep independent checks moving during failure repair. Measure progress by
observed outcomes and verified closures. Staffing and preparation alone
do not prove a fix.

**At 16 unresolved issues in the authorized stage, stop unrelated work
until that stage reaches zero.** Keep later issues visible and deferred.
Apply the [backlog limit](markdowns/team.md#backlog-limit)
on intake, recovery and dispatch. Keep diagnosing, fixing, reviewing, building
and proving fixes in parallel. Preserve every finding, including any excess.
Only verified resolutions leave the open list.

**After multiplayer repairs, default to the full Windows multiplayer suite.**
Follow the [repair loop](markdowns/team.md#multiplayer-repair-loop).
Start each eligible step as its own prerequisites pass. Run independent
checks alongside it. Require a separate focused run only for a genuine
prerequisite or coverage the suite cannot supply.

Complete and review the repairs affecting each check before ordinary
verification. Release all ready checks together. Group only by shared
inputs and dependencies. No fixed issue count limits a release.
If diagnosis requires new evidence,
MAIN applies [diagnostic admission](markdowns/team.md#diagnostic-admission)
automatically within the authorized stage. Never grant acceptance from that run.
The [repair batch rule](markdowns/team.md#repair-batch-rule)
controls every test start, including focused checks, synthetic cases, retries
and previously queued work. Only MAIN can release the current reviewed batch.
Check the actual release, inputs and user holds immediately before starting.
On failure, preserve the original evidence and pause only unstarted checks
that depend on the failed step or invalidated inputs. Keep running jobs and
independent releases in place. Repair and independently review the affected
path promptly. After MAIN releases the changed inputs, retest the failed or
invalidated checks from the first affected step, then resume ready successors.
Reuse passing receipts whose inputs and predecessors still match. Full
acceptance requires all mandatory evidence.
A timer, skill example or free resource never grants permission.

## Check scripts and paths before launch

- During preparation, the operator checks the exact command, scripts and
  generated helpers for each setup, build, test and retry. Use the target
  interpreter's parse-only check without executing the job. Validate data
  files, imports, required inputs, executable resolution, flags, quoting,
  working directory and output locations. Check generated scripts again
  after substitution. Treat runtime behavior as unproved until exercised.
- Trace each changed script through its helpers before release. Match the
  files they read to the recorded inputs for both focused and full runs.
  Check what must exist or be absent at each write, including on retry.
  A create-only writer requires a fresh path. Test changes only on isolated
  copies, verify the intended refusal and restore the original bytes before
  reuse. A failure during setup cannot satisfy a negative test.
- Resolve the actual checkout, slot, run and case roots. Budget the longest
  generated paths through every child, including Cargo package and unit
  directories, target triples, hashes, extensions, logs and cleanup paths.
  Check component, directory, executable and command-line limits separately
  for each tool. Unless the entire Windows route supports longer paths,
  keep the full file path within [260 UTF-16 units including the terminator](https://learn.microsoft.com/en-us/windows/win32/fileio/maximum-file-path-limitation).
  Apply stricter tool limits where required. A file existing on disk does
  not prove a child can launch it. Use short, unique locations inside the same owned root.
  Preserve isolation and check the exact generated path before use.
- Prepare independent checks in parallel. Record the script and input hashes,
  parser result, longest path and applicable limit in the existing run record.
  Reuse unchanged checks. At [invocation](markdowns/team.md#invocation-check)
  recheck changed inputs before starting the affected command. On failure,
  record zero starts for that command and the precise file, line or path,
  measured length and limit as applicable. Fix the owning generator or script,
  check sibling routes and repeat preflight. Keep unrelated work moving.
  Cover the original failure and a valid case in the next affected run.

## Start or resume

- For direct requests, carry out the authorized work and apply the
  [follow-through check](markdowns/team.md#follow-through-check) before
  reporting completion. Reuse existing approvals within their scope.
- A question requires a supported answer in the same turn. Check the
  available evidence and follow leads without another prompt. Keep working
  through failed lookups. Report concrete findings once. Only stop short
  when a real limit prevents further investigation, and identify that limit.
- Follow [Short wakes](markdowns/plan/delivery.md#short-wakes) for every
  assignment wake, including work outside an issue folder. Keep the task body
  in the assigned file. On resume read only its changed inputs and reuse
  verified unchanged inputs. Avoid duplicate reads and status pings. A wake
  grants no authority. Apply the existing invocation checks before any run.
- Confirm the user's scope and active holds. Read the [WRECKSHOP skill](.agents/skills/wreckshop-workflow/SKILL.md)
  for project work. For status questions read only the relevant current
  records. Do not launch jobs or contact other chats to collect status.
- Use the [startup and issue intake rule](#startup-and-issue-intake) before
  accepting work from the public checkout.
- Before changing anything, follow [issue recovery](markdowns/team.md#issue-recovery).
  Match the current role, stage, existing reservations and actual jobs to
  the [issue register](markdowns/issues.md), the assigned issue folder and the
  local queue. On compaction or restart, resume from the issue overview and
  its evidence, then confirm the actual inputs and operational authority.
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
  A roster, role or saved goal grants no new authority. Record issue facts
  in the owning issue folder. Operational handoffs carry pointers, reservations
  and release identity. Cross-chat messages require explicit user
  authorization for the current task. Never retry a denied send or relay it.
  Monitoring, nudges, refill and persistent goals require explicit scope.
  No automatic schedules.
- MAIN coordinates product assignments, resolves cross-component conflicts
  and authorizes verification and stage acceptance. Each specialist
  [integrates its own repairs](markdowns/team.md#integration-ownership).
  Warden owns workflow audits, skill maintenance and the derived issue register
  in a swarm. One lead owns the issue. Each contributor writes the assigned
  phase under [same-turn issue updates](markdowns/team.md#same-turn-issue-updates). In solo work
  maintain the same folders and index. Voice handles planning and user decisions
  outside worker rotation. Follow [Voice to MAIN](markdowns/plan/delivery.md#voice-to-main)
  for a single short pointer per actionable change. Never forward transcripts.
- During authorized monitoring, Watchdog reconciles only changed working-set
  pointers and revisions, intake signals, pickups and original receipts. Apply
  only exact preauthorized moves or transfers and confirm destination pickup
  before retiring the prior entry. Unload superseded or verified closed
  entries from the working set and flag affected index or archive entries to
  Warden. Preserve canonical folders and originals. Follow the
  [team procedure](markdowns/team.md#continuous-loop-when-requested). MAIN keeps
  execution and release authority. Warden keeps closure and the Git handoff.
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

## Issue records

- Put all authored issue facts and history in `markdowns/issues/WS-###/`.
  Each issue has four files with one writer per file at a time. `README.md` is the self-contained
  current overview. `repair.md`, `review.md` and `verification.md` hold dated
  details and link back to the overview without repeating mutable status.
  Keep raw evidence and authorizations in their original locations. Outside
  the folder, use operational pointers, hashes and release records.
- Start the overview with the issue ID and title, then link to the derived
  [issue register](markdowns/issues.md). Include standalone **Stage**, **State**
  and **Owner** lines. For an open issue, add **Next** directly after **Owner**
  with the next decisive action and its trigger. For a closed issue, put
  **Closed UTC** and **Archive UTC** directly after **Owner**. Open issues omit
  both current archive fields. An overview can retain **Earlier archives** after
  its state-specific fields as a comma-separated list of verified UTC dates.
  Use Finding, Repair and review, Verification and History sections and link
  to the three detail files.
  Keep the cause, correction, review scope, input identity, actual results,
  remaining proof and dated history sufficient for another owner to resume.
  Keep the public record safe and label missing facts Unknown.

### Startup and issue intake

- Start the public workflow in place on the verified checkout with existing
  roles and records. Preserve existing work and holds. Do not bootstrap a
  separate checkout, shadow backlog, synthetic identity or automatic task.
- Follow [Same-turn issue updates](markdowns/team.md#same-turn-issue-updates)
  before accepting issue work, including a confirmed defect found during
  non-issue work. Use the canonical folder for issue intake and keep only
  pointers and authority in operational records.
- Pairing is optional for authorized local work. An actual transfer requires
  pairing and confirmed destination pickup for the exact assignment, scope
  and revision before accepting the transfer. Follow the
  [transfer procedure](markdowns/team.md#watchdog-intake-and-transfers).
  Existing ownership and holds apply until that pickup is verified.

### Daily issue archives

- Set **Closed UTC** to the verified closure day in `YYYY-MM-DD` or to `Unknown`
  if historical closure is established but its day is unproved. Set
  **Archive UTC** to the same verified day. For an unproved historical day,
  record the actual initial archive admission UTC day explicitly in
  **Archive UTC** and keep **Closed UTC** as `Unknown`. Resolve date mismatches
  with MAIN using the original evidence before archiving. Never infer a day
  from a file timestamp or substitute today's date silently.
- Preserve the readable canonical folder permanently. The daily ZIP at
  `markdowns/issues/archive/YYYY-MM-DD.zip` holds byte-identical public issue
  text for the explicitly assigned day. Include only `WS-###/README.md`,
  `repair.md`, `review.md` and `verification.md` for eligible closed issues.
  Include eligible public script or patch excerpts in `repair.md` only.
  Leave binaries, caches and private evidence in their original locations.
- Treat finished UTC days as immutable. The current UTC day's archive can
  accumulate closed issues and must be marked provisional in the derived
  index. Repeating the command must leave an already archived snapshot
  unchanged. Warden lists actual ZIPs under `## Daily archives` after
  `## Closed`. For a reopened issue, retain the dated history and its earlier
  archived bytes. Never include the current files of an open issue.
- Follow the [archive publication procedure](markdowns/team.md#publish-issue-archives)
  under the applicable release. Use the approved MAIN executable's SHA-256 in
  `xmake ws -P tools/workflow/main --offline --cli-sha256=<reviewed-digest> codex <issue-command>`.
  Run `archive-issues`, then `generate-issue-index`, then `check-issues` and
  `check-issue-archives` before staging or publishing.

## Evidence-first repairs

- Read original evidence without changing it. In PowerShell, use full
  cmdlet names and literal paths, such as `Get-Content -LiteralPath` and
  `Get-FileHash -LiteralPath`. Give helpers descriptive verb-noun names.
  Before calling a new helper, use `Get-Command -Name <name> -All` to
  confirm the intended function resolves first. Rename the helper if an
  alias takes precedence. Leave shell aliases intact.
- If evidence goes missing, preserve the remaining originals. Restore only
  byte-identical copies verified against recorded hashes. Otherwise repeat
  the affected check under a fresh run identity and keep the loss recorded.
- For each failure, preserve the original result and establish the cause from
  the available evidence. If the cause is uncertain, use the existing
  diagnostic admission process. Keep observations separate from hypotheses.
- Inspect the adjacent inputs, callers, outputs, and failure and cleanup paths
  for the same defect. Reuse existing helpers and keep the fix in the owning
  layer. Give changed checks descriptive names and preserve existing safeguards.
- For an authorized full audit, use the existing chats in parallel to cover
  the backlog and the pipeline from test discovery, scripting, and build
  through the executed artifacts, runtime, cleanup, and results. Give each
  chat a distinct assignment and verify pickup. Work through the existing
  queue systematically. Fix confirmed defects in the same repair cycle,
  including related failures encountered during verification.
- Give each assigned chat a specific issue goal with its required passing
  evidence. When the user authorizes persistent goals, set those goals in
  the assigned chats. Fix findings within the chat's owned scope when found.
  When a different writer owns the change, bring that writer into the same
  issue immediately and have the finding chat verify the integrated repair
  with that writer. A handoff keeps the issue open. An owner carries each goal
  through diagnosis, integration, verification, and checkoff. Resume any chat
  that stopped with eligible work remaining. Keep the goal active through
  mandatory holds and resume it at the first eligible step.
- Use the multiplayer repair loop for affected sessions. For other work,
  prove the repaired path with the smallest sufficient check. Add a focused
  regression or refusal control when existing checks miss the failure. Reuse
  matching evidence and combine independent repairs before rerunning affected
  checks. For a runtime defect, require a passing execution against the changed
  inputs that exercises the original failure. If the run is held, keep the
  issue open with its owner, exact missing evidence, and release trigger. Run
  the check in the first eligible reviewed batch. Follow the existing repair
  batch and release rules for every run. Record the original failure, the
  integrated change and the passing result in the owning issue folder, then
  close the issue and its goal. A failed verification returns to diagnosis
  in the same repair cycle.
- Once verified, set the overview to Closed and retain the folder and its
  scoped passing evidence. Warden updates the derived open and closed index.
  If inputs change, mark the affected review or result and preserve independent
  evidence whose inputs still match.
- Report the passing evidence or the exact blocker. Keep updates brief and
  use the rest of the turn to advance the work.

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
  [Reuse compatible Bevy artifacts](markdowns/skills/tooling.md#bevy-build-reuse)
  on builds, tests and retries. Record why a cold build is necessary before
  choosing one. Preserve required isolation and verify the current executable.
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
