# Finding and changing a test

Start with the failing `suite/case` and the original inputs. The
[workspace task](../xmake.lua) routes `xmake ws` to the shared Lua runner.
The runner selects named suites. Each suite's `run.lua` selects individual
cases. Scripts coordinate the work. Chats can author and review changes.
A transcript, local queue or another chat must never be a runner dependency.
Use the [portable pipeline](skills/tooling.md#portable-pipeline) and
[batch rule](team.md#repair-batch-rule) before any execution.

## From a failure to a file

Trace `gameplay-compare/wrong-recipient-tick` from the
[suite manifest](../tools/tests/suites/gameplay-compare/suite.json) to
[the case](../tools/tests/suites/gameplay-compare/cases/wrong-recipient-tick.json)
and [coordinator](../tools/tests/suites/gameplay-compare/run.lua).
It changes B's confirmed tick at entry. The comparator must report the
specific tick or process mismatch. A missing input cannot satisfy that
control. The result concerns a synthetic trace only.

| Question | Selection from the checkout root |
| --- | --- |
| Which exact selectors and sources are registered? | `xmake ws test-list` |
| Does the original refusal still occur? | `xmake ws --offline test-case gameplay-compare/wrong-recipient-tick` |
| Are all comparator controls intact? | `xmake ws --offline test-suite gameplay-compare` |
| Does the batch also need the busy parent's helper allocation check? | `xmake ws --offline test-batch gameplay-compare/wrong-recipient-tick,workflow-scheduling/turn-capacity` |

Use the primary workspace outside validation slots and fixture runs.
For an admitted slot follow the [isolated lifecycle](organization.md#validation-scope-and-recovery) and its host limits.
Its controller supplies the selected child and step. Never start a child directly.
Registered execution requires `--offline` and a matching host and target.
Keep listing independent of installed SDKs. Use exact, case-sensitive
selectors. Check the [runner interface](../tools/tests/suites/README.md)
for current options, availability and receipt fields. Preserve the original
role, checked artifacts, scenario and test inputs. A listed
legacy name cannot establish a runnable port. Reject unknown, duplicate and
overlapping selections before starting any part of the batch.

## Inputs to preserve

Use `--test-inputs=<file.json>` before the command. The root JSON object
maps suite names to input objects. For example, a closed timing review uses
`{"rendering-timing":{"ManifestPath":"path/to/manifest.json"}}`. A host path
belongs in the operator's local input, never in the shared manifest.
A hand-written `ManifestPath` manifest needs `launcherResult`, a `{Path, Sha256}`
pair naming the `result.json` of a passed, released `live-session` run. Its
three captures lie in that run folder.
Use `--target-os` and `--target-arch` for a supported target. A target flag
cannot change the detected host or authorize a cross-target run.

Use the [per-suite requirements](../tools/tests/suites/README.md#inputs-and-target),
[input preflight](../tools/pipeline/core/verification_inputs.lua) and actual
coordinator. A focused `launch-startup` check needs the built command
`Program`, its Cargo tree lines in `Dependencies` and a fresh `Work` under
`.data/`. For the full suite supply all three together or allow the
[startup preparer](../tools/pipeline/domains/launch/startup_prepare.lua)
to build the inputs on a supported host under the same release.
Preserve the role on trial evidence. A focused ABI replay
requires the original verification `RunId`, uppercase `ReceiptSha256` and
`WorkerLogSha256` for worker checks. It runs no new guest. Pair frames
with their original role and controls. Blender cases
need the approved Blender installation. Preserve Linux compiler identity
and the reviewed driver digest. For eligible non-suite commands use
[host tool inputs](../tools/tests/suites/README.md#host-tools-for-launch-and-evidence-readers)
separately from scenario and evidence arguments. Keep secrets out of
command lines, input files and receipts.

## Add or split a case

1. Freeze the expected observation, failure reason and unchanged state
   where applicable. Locate the [inventory](../tools/tests/expected.json),
   acceptance check and original selector. Preserve existing IDs, counts,
   dependencies, ordering, pins, time limits and negative controls. For
   an approved addition update `RequiredSuites` and `RegisteredCounts`
   independently of discovery. Never derive expectations from the run.
2. Under `tools/tests/suites/<lower-kebab-slug>/` declare schema 1 in
   `suite.json` with matching `name`, `coordinator` set to `run.lua` and
   ordered `cases`. Each unique `id` maps to a unique relative `file`
   under `cases/`. See the [manifest and runner contract](../tools/tests/suites/README.md#register-a-suite).
   Reject redirected, missing and duplicate sources.
3. Put the actual stimulus and checks in one descriptive JSON or Lua file.
   Share fixtures and readers under the appropriate domain. Keep related
   assertions together. A selected case must stand alone. Never rerun an
   aggregate and filter its summary. Bind a native selector to the real
   source file, package, features, test binary and exact test name. Require
   exactly one execution. Reuse a shared reader for data-only assertions.
4. Export `run(ctx)`. Use the absolute root, suite and work directories.
   Consume `ctx.cases` in order and preserve each relative `file` exactly.
   Check `ctx.cancelled()` before every case, including native dispatch.
   Preserve completed receipts on interruption. Raise an error with suite,
   case and source on any mismatch. Return the exact requested scope and
   case identities only after collecting all required evidence.
5. Review discovery and dispatch together. Trace compatibility selectors
   to the same implementation. Compare the independent inventory in both
   directions. In the next admitted batch cover unknown IDs, omissions,
   duplicates, wrong failure reasons and cross-run evidence. Require the
   original full suite even if all cases passed in focused runs.

## Outputs and admission

Give each attempt and case fresh mutable output. The [master](../tools/pipeline/core/runner.lua)
creates `.data/validation/verification/<run>/<index>-<suite>/` and passes
it as `ctx.work_dir`. Its shared helper gives each case a child directory.
Use [isolated subject runs](organization.md#three-matching-trees) for
separate native outputs. Preserve
native receipts and logs. Share immutable inputs only. Keep output writers,
ports, process lifetimes and final consumers explicit. Report the suite,
case, source, expected and observed result and original failure. Retain
the plan, partial selections and final record in the same run directory.

Observe the [invocation check](team.md#invocation-check) at each start.
For [diagnostic admission](team.md#diagnostic-admission) follow the
registered route's `--diagnostic` requirement. Inspect the master's verdict
even when all individual captures succeeded.
A cancellation signal must reach the runner at each selection and case.
Follow [batch cancellation](../tools/tests/suites/README.md#stopping-a-batch).
The script cannot see external holds or peer outcomes. Separate invocations
when fresh admission is necessary. Never combine work to bypass a start
check. Apply the [verification order](team.md#verification-order) and release
independent groups separately when a failed selection would stop the rest.
Follow [resume after a failure](team.md#resume-after-a-failure). Preserve the
original ordered selection, results and teardown evidence. Pause only
dependent unstarted checks. Keep running jobs and independent releases.
After repair and independent review, use the released resume route where
supported. Give the resumed run a fresh identity linked to the original.
Retry the first failed or invalidated case before its pending dependents.
Retain verified passes whose inputs and predecessors still match. Until
resume is available for the selected check, release its existing exact
case or batch command on the same dependency basis.

Reconcile required, executed, reused, failing and pending cases against
the original selection. Unstarted, skipped and inconclusive requirements
stay open. A diagnostic, listing or compiled target earns no pass.
Find the issue through the [derived issue register](issues.md). Follow
[repair checkoff](team.md#repair-checkoff). Record the scoped verdict and
evidence pointers in the issue folder's verification page, and update the
overview with the current result and next check. Preserve raw receipts in
their original locations. Before any retry, recheck the exact inputs and
current MAIN release at [invocation](team.md#invocation-check).

## First-party ownership map

The [independent inventory](../tools/tests/expected.json) names the required
suites. The [registry](../tools/pipeline/core/registry.lua) reads actual
declarations. Check native selectors separately. Use the [fixture coverage
register](../tools/tests/register.json) for inherited regression mappings.
Compare `RequiredSuites` and `RegisteredCounts` with current declarations.
Use [server groups](../tools/tests/server-groups.json) for their ordered
counts and digests. Groups overlap suites. Never add their sizes to the
suite totals or infer a physical file count from either inventory.

These families describe source boundaries. Use the [regular role directory](team-codex.md#role-directory)
for routing when work resumes. Keep the assigned issue owner and existing
reservations. MAIN confirms product assignments and independent review.
Warden routes authorized workflow work. Daybreak Lead retains protected
decisions and integrates the sensitive providers. Follow the
[handoff procedure](team.md#parallel-assignment) before transferring writes.
A family name grants no capacity or authority.

| Source family | Regular routing | Source coverage |
| --- | --- | --- |
| Verification | QA Infrastructure with QA Evidence for expectations | [Workspace routing](../xmake.lua), [master and registry](../tools/pipeline/core/), `layout`, `discovery` and `verification-contract`. Include command forwarding, role features, SDK links, receipts and Cargo result reconciliation. |
| Scheduling | Warden for workflow intake and Build & Tooling for platform identity | [Planner](../tools/pipeline/domains/scheduling/), [platform identity](../tools/pipeline/core/platform.lua) and `workflow-scheduling`. Synthetic intake, readiness, recovery, reservations, helper capacity, release and handoff checks grant no authority. |
| Build | Build & Tooling for setup, dependencies and packaging | [Build](../tools/pipeline/domains/build/) covers `build-*` for cache, consumers, consumers-built, dotnet-pack, linux-cpu, notices, run-history, target, validation-lifecycle and website. Include setup, compiler and linker pins, package checks, role artifacts, upstream comparison, stale receipts and isolated slot recovery. |
| Launch | Build & Tooling with QA Release for lifecycle evidence and Daybreak Startup for protected startup decisions under Daybreak Lead | [Launch](../tools/pipeline/domains/launch/) covers `launch-*` for entry, fixtures, graph, pins, preflight, startup, terminal, trial-closure, trial-routing and trial-rust. Check supervised processes, scenario preparation, wrapper exit and final publication independently. |
| Gameplay | Gameplay with Client & Studio for client observations | [Gameplay](../tools/pipeline/domains/gameplay/) covers `gameplay-*` for compare, contact denial, encounter, lifecycle, presenter, D-29, Full plan, impairment, movement, observations, rejoin, replacement, simulator, trace, variants and trial baselines, joint, occurrences, pair, retained, sources and terminal. Preserve vector order, negative controls, checkpoint identities and live state. |
| Rendering | Client & Studio with QA Evidence for timing | [Rendering](../tools/pipeline/domains/rendering/) covers `rendering-*` for display, foundry, frame-evidence, frames, performance, physics and timing. Preserve independent frame, camera, H11, timing, Blender operator and GLB verdicts. |
| Backlog | QA Infrastructure with Creator SDK, Engine and the relevant source owner | [Native checks](../tools/pipeline/domains/backlog/) cover `native-*` for ABI, guests, Rust client (including inline), server, trial client, trial server, worker check, CLI, trace and world. Retain independent package, binary, role, feature and guest identities. |
| Governance | Warden for workflow and skill upkeep, Voice for confirmed decisions | Project guides, plan, skill and contributor examples. Verify changed guidance against the actual source, including the [skill checks](../.agents/skills/wreckshop-workflow/SKILL.md#maintain-this-skill). |

### Coverage beyond a suite name

- A JSON declaration selects a behavior. Check the native `filter` and
  `source` against the [Rust coordinator](../tools/pipeline/domains/backlog/rust.lua)
  and the actual harness. The [worker trace case](../tools/tests/suites/native-rust-worker-trace/cases/worker-trace-bounds-widest-reply-and-refuses-oversized-format.json)
  points to a separate Rust file. The [client input case](../tools/tests/suites/native-rust-client-inline/cases/physical-keys-only-drive-manual-clients.json)
  selects its [own test file](../game/client/play/cases/input/physical_keys_only_drive_manual_clients.rs).
  The [suite manifest](../tools/tests/suites/native-rust-client-inline/suite.json)
  records [the parent module](../game/client/play/input.rs) in `native_source`.
  Keep the `native-rust-client-inline` suite name for compatibility.
  Respect writer reservations and Daybreak ownership. When moving a test,
  preserve its module scope, exact selector, role, feature and host conditions.
  Update both source bindings. Report declarations, physical splits and
  observed harness results separately.
- Test Infrastructure and Testing & Validation reconcile Cargo with
  [game](../game/), [world](../game/shared/world/tests/), the
  [worker](../game/runtime/addon-worker/) and its CLI test. Individual
  trial selectors also occur under Launch. Count a shared native test once
  per required configuration. ABI replay, a delivered binary or a worker
  summary alone cannot establish exact case coverage. Include all nine
  [package validation manifests](../addons/), SDK adapters and the
  [Blank](../experiences/blank/) and [movement](../experiences/movement/)
  experience contracts.
- A compatibility route can require more than one suite. Trace
  [command expansion](../tools/pipeline/core/commands.lua), including
  trial closure's ordered child checks. Keep the original role selection
  separate from `launch-trial-rust` as a whole. The role adapter reports
  only the selected role. The full suite requires the complete client,
  server and incompatible-client inventories. For registered suite execution
  omit `Role`. A focused case can supply only its own matching role.
- Build includes the [Rust .NET packer](../tools/addons/dotnet/pack/),
  [site](../website/), licenses, pinned archives, language compilers and
  [upstream comparisons](upstreams.md). Keep read-only notices and cached
  comparisons separate from regeneration and fetch. A Linux CPU subset
  cannot cover package-wide tests, graphical checks or platform qualification.
- Startup & Selection covers process, scenario and fixture lifetime.
  Tooling & Builds covers slot admission and cleanup. Networking coordinates observations in
  [live gameplay](../tools/live/gameplay/) and the [simulator](../tools/tests/multiplayer/simulator/).
  Assets & Shaders covers [Foundry](../tools/foundry/). Rendering & UI reviews the actual render evidence.
  The standalone Bevy prototype remains outside workspace registration.
  Keep upstream tests under [dependency validation](plan/delivery.md#dependency-validation).
- Keep [Daybreak decisions](team.md#security-holds-and-daybreak) and
  [LIVE-01](plan/acceptance.md#first-playable-decision) separate. Every
  unregistered or blocked requirement stays open in its existing record.
  A platform descriptor, source port or offline fixture cannot close it.

### Trace a remaining dependency

Follow the caller to the actual file read or executable. Classify each
reference before retiring a script. Preserve the raw failure evidence in
its original location and record the finding in the owning issue folder.
Carry the issue and evidence pointers in the handoff.

| Boundary | What to inspect |
| --- | --- |
| Test inventory | [Discovery](../tools/pipeline/core/registry.lua) reads suite manifests. [Layout](../tools/tests/suites/layout/cases/) checks the active inputs. Historical script names in migration records identify the original cases only. |
| Build inputs | Follow [build dispatch](../tools/pipeline/core/build.lua) into the named domain. Include [consumer source checks](../tools/pipeline/domains/build/consumers_native/src/surfaces.rs), [target policy](../tools/pipeline/domains/build/target_source.lua), compiler records, native helpers and locked dependencies. The C# revision-setting check reads [managed.lua](../tools/pipeline/domains/backlog/managed.lua). |
| Launch and review | [Launch dispatch](../tools/pipeline/core/launch.lua) resolves separate providers for play, staging, sessions, [gameplay review](../tools/pipeline/domains/gameplay/live.lua) and [rendering review](../tools/pipeline/domains/rendering/live.lua). A missing provider blocks that command. Keep the [original scenarios](../tools/live/scenarios/), reviewed hooks and independent receipts until their exact replacements are qualified. |
| Offline fixtures | A [gameplay case](../tools/pipeline/domains/gameplay/coordinator.lua) can carry the old script path as provenance. Process preflight can recognize an old shell command as a conflict. Neither observation establishes that a script ran. |
| Runtime | [Connection files](../game/shared/networking/connection/files.rs), [issuer](../game/server/authority/issuer.rs) and [control files](../game/server/authority/control_files.rs) use [native process handling](../game/shared/networking/connection/private_process.rs) and Daybreak's [private-files helper](../tools/pipeline/domains/daybreak/native/). Check the [published helper and receipt](../tools/pipeline/domains/build/README.md#handoffs) beside the correct role or test harness. |
| Live admission | The [session launcher](../tools/pipeline/domains/launch/session.lua) calls [Daybreak's provider](../tools/pipeline/domains/daybreak/launch.lua) through `prepare`. [Role supervision](../tools/pipeline/domains/launch/live_roles.lua) rechecks the reviewed helper digest, role evidence and provider admission before start. Follow the [mode limits](../tools/live/scenarios/README.md#first-playable-scenario). Helper installation alone grants no live approval. |

Use the [archived tooling](https://github.com/ZSG-Studios/WRECKSHOP/tree/305459cd8e103b65a2d7c4fe1e402a0e373acfe4/tools)
for rollback and comparison. Compare command behavior, checked inputs,
role artifacts and counts. Record native qualification separately for each platform.
