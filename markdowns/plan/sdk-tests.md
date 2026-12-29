# SDK and language binding tests

[Creator API](creator-api.md) · [Public ABI](abi.md) · [Acceptance register](acceptance.md) · [Check order and owners](delivery.md)

Every public gameplay or authoring operation needs an executable creator example and an
independent check of what happened. A guest can catch a bad return value.
Only an outside observer can tell whether a reported success actually moved
the body, updated a peer or drew the right image.

This is a test plan. The [addon build path](../skills/tooling.md) and
[worker checks](../../game/runtime/addon-worker/src/check.rs) target movement.
The additional packages, suite discovery, live harness and checks below are
proposed. Keep the [movement v2 exchange](runtime.md#keep-the-existing-movement-abi),
records and existing packages unchanged.

## SDK foundation

After [Stage 1 completion and explicit resume](acceptance.md#sdk-foundation),
require **SDK-FOUNDATION** before Stage 2 features. On Windows x64, test the movement v2
contract through the [addon builder and isolated worker](../wasm.md).
Keep all nine original fixtures as unchanged conformance references.
Reuse their toolchains, adapters and expected cases. No new gameplay
operation, protocol migration, installed SDK or editor is required.

1. Freeze one starter case per [language](../../sdk/languages/README.md).
   Each starter opens on an editable, idiomatic movement handler with
   named inputs, units and results. The SDK supplies the bridge and build
   wiring. Keep the rule in the creator's language. Do not expose buffer
   offsets, export functions or runtime setup as tutorial steps.
2. Have a reviewer new to the starter build and run it using the documented
   Xmake path. Build the starter separately from its reference. Record
   the edited source and loaded module or payload identities so a cached
   reference cannot stand in for the creator's code.
3. Check the real worker reply against independent expectations. Starting
   at four steps and one hit, a contact gives five steps and two hits.
   From the same starting state without contact, expect five steps and one
   hit. In a disposable copy, omit the hit increment. Require the contact
   check to catch that specific error. Use the diagnostic to fix the rule,
   rebuild and pass both cases. Preserve the original failure.
4. Apply the [review criteria](#creator-usability) below. Record a separate
   result for each language and require all nine before closing the checkpoint.
   This establishes an editable worker example only. Keep live multiplayer,
   new operations and installed tooling on their own acceptance paths.

## Binding changes

At the [first general exchange](abi.md#first-public-exchange), prove the
[change workflow](abi.md#changing-a-field-or-function) on a disposable test
contract. Keep the fixed movement v2 fixtures unchanged. Use these controls
as the affected SDK features land. Require all nine before N2 closes.

1. Freeze the expected signatures and outcomes independently. Add an
   optional field and a function in one feature. Implement the function
   once. Regenerate the host records, bindings, completions, docs and
   examples. Compile and run a caller in each language. Check omitted and
   explicit values, an unavailable function and a real successful call.
2. Change a shared type used by two features. Verify both update while an
   unrelated feature stays unchanged. Fix a single emitter and require the
   other eight outputs to remain identical for unchanged inputs. Compare
   incremental results with clean generation. A second unchanged run must
   produce no output changes.
3. Leave one stale binding in the candidate, then try a removed argument,
   a changed unit without a version change and a name collision. Run each
   fault separately. Require a precise diagnostic and block packaging.
   Check that the last accepted SDK still builds the original caller.
4. Repair the source definition or emitter and repeat the affected cases.
   Verify supported old callers and the new examples against the same
   provider. Keep installed and prior-release checks at their existing gates.

## Creator usability

Use the [first addon](creator-api.md#first-addon) as the beginner path.
Test Infrastructure owns the case list. Language owners provide runnable
examples. A reviewer familiar with the language but new to the example
performs the task using only the published starter, help and diagnostics.

1. At N2, start from a clean staged SDK in each of the nine languages.
   Read a value, make one authorized change and handle one refusal using
   the public binding. Run through the ordinary loader. Check the effect
   independently. Keep unavailable later features out of this prerequisite.
2. As each starter task becomes available, register one case per language
   before discovery. At TOOL-01 require all four tasks in all nine languages
   on the clean installed SDK. Verify creation and rerun from both CLI and
   editor, including a fresh project with optional extensions disabled.
   Change an asset, label or position and check the new result to rule out
   a canned demonstration. Reuse the normal operation tests for host evidence.
3. Break an asset reference and try a change without its required grant.
   Verify the error names the operation, affected asset or permission,
   creator file and location where available, and a corrective action.
   Fix the reference or use an authorized configuration and rerun. Check
   for no effect on failure and one effect on success.
4. Record the editable source diff, steps, time to first visible effect,
   help needed and any confusing diagnostics by language. Review each
   ordinary handler for a few readable statements. Count required setup
   and callbacks separately so hidden boilerplate is visible. Never trade
   clarity or error handling for a line count.

Fail the affected case if the reviewer needs private documentation, manual
bridge wiring, edits to generated files, another language, author coaching
or an unexplained workaround. A missing example, silent failure, mismatched
help or incorrect effect also fails. Fix the binding, template or guidance
and repeat the failed task from a clean project. Record staged and installed
results separately. Low-level movement fixtures alone earn no usability pass.

## Define the expected tests first

For new tests, follow the [test authoring guide](../testing.md).
Use the [expected inventory](../../tools/tests/expected.json) and the
[review and discovery procedure](audit.md#build-readiness). Freeze the
expected cases before discovery. List each public operation by stable ID,
version, required or optional capability,
units, valid realms, outcomes, lifecycle, applicable targets and acceptance
case. Compare discovery with the expected cases for the current stage.
Record future cases as pending. N0-REG needs no installed SDK. As schemas,
generated bindings and packages become available, compare each with the
inventory in both directions. Repeat against the installed candidate in
TOOL-01 before R5 acceptance. Fail on an unexplained addition, duplicate,
omission or changed meaning. A missing binding cannot shrink the expected set.

Expand each operation across all [catalog languages](../../sdk/languages/README.md)
and each applicable context. The IDs are `rust`, `c`, `cpp`,
`zig`, `odin`, `c3`, `assemblyscript`, `csharp` and `luau`. A client and
server operation starts with 18 language and realm pairs.
Each editor-only operation has nine authoring cases per supported editor
target. Shared source compiles into its consumers. Check
wrong-realm use separately against the documented outcome. Record editor
play, packaged client, listen host and dedicated server as execution contexts.

For each new capability, prove the binding and Rust owner, then its actual
host integration and public guest operation. Use a Bevy plugin or thin
adapter for Bevy features. Include discovery,
success, refusal, removal and restoration before declaring language support.
Keep pure authoring tools outside the gameplay matrix. Refer sensitive cases
to Daybreak under the existing review rules.

## Wasm authoring tools

For TOOL-01 and TOOL-02, build a real [authoring addon](creator-api.md#develop-and-inspect-a-project)
in each language from the installed SDK. Give it an editor declaration,
its own Wasm module or guest payload and a validation suite. Keep it out of
the game's client and server profiles. Run the following test on two
workstations with the ordinary editor host and public bindings.

1. **Build and activate.** Compile the C++ reference tool to Wasm. Install
   its folder and archive separately. Verify zero starts on discovery.
   Explicitly select and enable it for the project. Repeat with each
   language's actual runtime. Record the module, payload and activation ID.
2. **Guest self-test.** Register a command and dockable panel. Select a
   nested crane hinge and bind its inspector and viewport gizmo to the same
   authored limit. Drag from 30° to 45°. Check one completed transaction,
   matching radians and a new revision. Undo to 30°, cancel a drag, then
   save a 60° edit. Run an import action and check its typed result.
3. **Independent editor check.** Drive the command, focus and drag through
   real UI input. Redock the Feathers panel, resize the Bevy viewport and
   edit the field by keyboard. Verify one edit per commit and no camera motion
   while typing. Undo, refocus the scene and pick the same hinge at its new
   screen position. Compare the displayed handle, saved field (π/3 radians),
   undo history and imported asset with independent expectations. A false
   guest pass after omitting the edit must fail the external comparison.
   Repeat with a representative bundled Wasm tool using the same public
   operations. Exercise startup with that tool disabled and safe mode. Disable
   it during a pending job. Verify zero late callbacks and preserve unsaved
   edits, undo history and its settings. Re-enable it without duplicate
   registrations. Check that another tool keeps its own settings and still
   works, including when the first tool's dependency is missing.
4. **Inspect and measure.** Choose two profiles with different addon graphs
   and settings. For each, compare the tool's project view against the
   expected graph and the actual Play session. Reopen the first capture
   and verify that its settings still match the first run. Trace a known failed request
   to its addon and tick. Match a guest span and counter to the independent
   [diagnostic capture](diagnostics.md#acceptance). Repeat with capture off
   under PERF-05. Keep the same game state and event counts.
5. **Remove and repeat.** Open the shared project on a clean machine without
   the authoring tool. Make and undo an edit with stock controls, then recook,
   export and repeat preview, standalone, listen and dedicated play with
   packaged clients. Compare the same saved inputs, game guest digests,
   settings, imports and observed hinge behavior with the tool-enabled run.
   Verify that project and game package dependencies omit the editor tool.
   Require zero editor registrations or editor calls in every game process.
   An editor-only operation must be absent from gameplay discovery even when
   the editor remains open.

Apply the [two verdicts](#two-independent-verdicts) to each representative
tool. Exercise incompatible versions in the [editor workflow](editor.md#creator-workflows).
Keep these results separate from the gameplay exercises below.

## Real addon packages

Group related operations into small suites such as `hinge-read`, `route-goal`
and `ui-action`. Give each package an independent build and run through the
normal creator workflow. For example, a proposed `hinge-read-rust` lives in
`addons/rust/hinge-read/` with the following files.

| File | Responsibility |
| --- | --- |
| `addon.toml` | Stable ID, version, language, shared source and profile references |
| `client/profile.toml` and `server/profile.toml` | Ordinary realm selection, with separate source only where behavior differs |
| `shared/src/` | Idiomatic calls through the shipped binding, case sequencing and internal assertions |
| `tests/validation.toml` | Suite identity and references to versioned cases, required operations, inputs, expected observations, deadlines and tolerances |
| `tests/` | Package-specific input files, independently authored expected outputs and reproduction notes |

Use one reviewed set of common wire vectors under `sdk/abi/` for all bindings.
Reference cases by stable ID. Keep expected values outside generated code.
Use each language's real compiler, runtime and payload, including managed C#
inside Wasm and Luau.
The same addon must run alone in a minimal experience without any sibling
test addon. Supply ordinary scene data, a peer or a device where required.

Extend [`xmake ws`](../../xmake.lua) and the layout checks to discover
these packages by manifest and suite, select one case independently and run
the full inventory. Map package validation metadata to the shared JSON suite
definitions without changing addon formats. Keep existing movement selectors
working. Test a missing suite, an unknown suite and an omitted language.
None may fall back to movement.

## Two independent verdicts

1. **Inside the addon**, call the public SDK, check typed results, sample ticks,
   ordering and state transitions, and count expected callbacks. Report the
   case ID, expected and actual value, first mismatch and completion through
   ordinary public diagnostics. A crash, timeout or missing completion fails
   a case that expects success.
2. **Outside the addon**, drive a known input through the real loader and
   worker. Observe committed Bevy state, event counts, peer views, persisted
   records or device output independently. A read-only observer may record
   host state. It must never perform the guest's action, grant extra access
   or inject a successful reply. Keep gameplay in Wasm, including first-party
   examples. No privileged test export or raw engine access for guests.
3. **Compare both** with hand-calculated vectors or independently measured
   references reviewed before implementation. Never generate the expected
   result from the binding, its serializer, the service under test or a
   previous run of that service. For rejection before guest startup, require
   a specific external diagnostic, zero starts and zero effects.

For reads, have the guest publish the status, value, sample revision and
sample tick it actually decoded through an ordinary typed observation.
Keep absent fields absent and encode 64-bit values losslessly. Compare
the observation against an independently authored expected result at the
same sample. A correct host snapshot or a guest pass flag alone cannot
establish that the binding decoded the result.

Prove the checks can fail. In disposable variants, swap two signed fields,
return success without requesting a change, emit a false guest pass and
duplicate one event. Deliberately corrupt a read binding so it decodes an
absent sample as successful zero, then round a 64-bit tick in a separate
variant. Require the external comparison to fail by case ID even when the
host supplied the correct reply. Also suppress a result file and verify the
aggregate cannot pass. Restore the original inputs and repeat the positive
control.

## Evidence by layer

| Layer | Decisive checks |
| --- | --- |
| Schema and generated SDK | From main with two fresh output roots, use the tracked definitions and generator pins to regenerate disposable outputs under `.data/`. Compare bytes between roots and validate stable IDs, types, layout, status mapping, units and examples against independent expectations. Compile independent consumers using only the exact versioned SDK retained as release evidence. Exercise the [value and lifetime vectors](abi.md#binding-acceptance), including 2⁵³ + 1, signed extremes, fractional conversion, UTF-8, wrap and rounding boundaries. |
| Wasm worker | Execute the actual module and payload. For 0B-REF cover every movement mask, short input, limits, reserved fields and recovery. With mask 5, hidden X, direction −1, contact 1, steps 4 and hits 1, expect observed X 0, direction −1, steps 5, hits 2 and one acknowledgement. Check exact reply bytes independently. |
| Live loader | Resolve the installed package, start each applicable realm and correlate guest request, worker response and committed effect. Distinguish zero, absent, stale, denied and unavailable. Exercise an invalid final command in an atomic group separately from independent mixed-status reads. Keep grouped tests outside v2. |
| Lifecycle | Repeat start, pause, resume, stop, reload and world replacement. Cancel before completion, repeat cancellation, interrupt a worker and retry a lost reply. Check one terminal outcome per request, no duplicate commit, no callback into a retired generation and continued operation of an unrelated addon. |
| Installed products | Repeat the same package in editor play and packaged sessions. Exercise prebuilt play without compilers and the separate installed creator build journey. Preserve distinct verdicts for worker, headless, graphics, multiplayer and installed evidence. |

## Observable scenarios

- **Hinge and contact.** Start with an unsampled hinge, then a closed one.
  Distinguish absent from zero. Cross a threshold during tick N. The guest
  first sees sample N at N+1, even with two ticks in one frame. Compare the
  reported angle with the relative orientation of the two bodies around a
  known axis. Include a read with tick 2⁵³ + 1 and revision 2⁵³ + 3 in the
  [decoded-value check](#two-independent-verdicts). Hold past the threshold
  and require one cue. Reopen a saved gate without replaying it.
- **2D and 3D.** Run a planar maze and a bridge directly above a road.
  Check the chosen floor, a closed door, a disconnected goal and cancellation
  as geometry changes. Compare actual Rapier displacement with measured
  world poses. Repeat with a rotating support. Require one step per active
  authoritative space and no extra effect during correction.
- **Network and storage.** Use an authoritative host and two separate clients.
  Transfer control during a drag, disconnect, retry and join late. Compare
  the same confirmed tick and revision on both peers. Reopen a populated
  save and check ownership and exactly one durable change.
- **Input, UI and shader.** Have an operator use a physical keyboard, mouse
  and controller to activate a named action, change focus and open a panel.
  Compare visible state, accessible focus and action count. Drive a known
  WESL material parameter and compare a captured region against specified
  colors and tolerance. Repeat with the addon disabled. Record hardware,
  backend, resolution, operator steps and observations.
- **Speech and sound.** Run a fixed offline English recording and a live
  microphone session. Check transcript, selected tool, captions, cancellation
  and silence after mute. Listen to synthesized output and record intelligibility
  separately from PCM delivery. Include missing packs and device changes.
  Headless results cannot close device checks.

## Composition and compatibility

Test a blank experience with zero guests first. Compose the independent
packages under `experiences/<id>/` using `experience.toml` and client, shared
and server profiles. Run the same package unchanged in Sandbox and another
experience. Combine a C++ tool, C# sensor and Luau alarm. Remove each in turn.
Check declared dependency failure or optional degradation, no leftover UI,
subscriptions or timers, and successful restoration. Omit the Rust service
separately and confirm the [feature removal contract](bindings.md#adding-or-removing-a-feature).

Exercise the [inventory and crafting contracts](contracts.md#reserve-ingredients)
and [inventory acceptance cases](service-boundary.md#inventory-acceptance-cases)
with both [independent verdicts](#two-independent-verdicts). Rotate each
language through provider and consumer roles against a known other-language
peer. Build from the reference package alone.

- **PLAY-03.** Bind inventory first as an independent Rust game part with
  no crafting startup dependency. Bind the C# crafting provider second,
  requiring inventory. Then bind the round controller and the AssemblyScript
  workbench as separate consumers that require crafting. With no HUD, run
  the workbench request and trace its child call to inventory. Independently
  observe one matching reservation, one job start and one stock change.
  Replace crafting at activation without changing consumer digests. Deliver
  a late reply from the retired provider and require zero new jobs. A missing
  optional event leaves the job usable.
- **PLAY-03 startup controls.** In one variant omit the required inventory
  part. In another keep all parts and make inventory require crafting at
  startup, completing a real required cycle. Require distinct missing-provider
  and cycle diagnostics. Neither variant activates the candidate composition
  or changes stock. Restore the valid graph and repeat the positive case.
- **PLAY-04.** Race the game and workbench for one unit with the HUD present.
  Guests check their own request IDs, terminal results and event counts.
  Force a client correction across confirmation and replay the recorded
  deliveries with different worker timing. Independently compare the server
  receipt, stock revision, job count and both peers' confirmed views with
  an uninterrupted control. Require one winner, no repeated reservation or
  cue, and no new live service request during replay.

For the live [ABI negotiation fixture](abi.md#compatibility-and-values),
build one consumer supporting 1.0–1.2 and keep its binary unchanged. Pair
it with a provider supporting 1.1–1.3. Require discovery and an invoked
operation to select 1.2. Compare the optional field added in 1.2 against
the independent vector through the guest's decoded-value observation.
Repeat with a 1.1-only provider to prove the declared absence behavior.
This controlled fixture can run before a prior release exists.

For COMPAT-01 retain real prior-minor binaries and populated saves as soon
as available. Test a renamed field with its ID retained, added optional
fields, unsupported required features, unknown status, incompatible major,
failed migration and rollback. Distinguish recompiling source from running
unchanged binaries. For V1-01 repeat from the oldest promised same-major
release. Require two independent consumers and a networked case for promotion.

## Cost and reporting

Follow the [cost method](abi.md#cost-of-a-call). Compare the generated call
with direct exchange of identical data and outcomes. Separate cold load,
first call, warm calls, worker transport and end-to-end time. For future
batches of 1, 4 and 16, report total and amortized time per item, crossings,
copies, allocations, throughput, median, p95 and p99. Reject changed results
or extra per-field crossings. Set budgets before measurement. For each
language measure touched private commit across host and workers at every
active store count from 1 through 16. Report each steady value and peak,
then subtract the one-store value from the sixteen-store value and divide
by fifteen. Keep parked and mixed-language results separate from 0B-CS.

Use the [common subject paths and retention](../organization.md#run-history).
Mirror the same run ID under `.data/logs/`, `.data/testing/` and
`.data/validation/` where used. Keep addon receipts under
`addons/<language>/<type>/<run>/result.json` in validation. Link from
`workspace/addons/<run>/result.json` to each child and related experience,
worker or hardware evidence. Preserve release decisions outside disposable
history before the default five completed runs per subject roll over. Use the
[durable records](acceptance.md#evidence-rules).

Record the frozen inventory, revision and local changes, command, toolchain,
SDK, ABI, worker, package and artifact identities, role, device, case ID,
operation, language, realm, input, expectation, tolerance, both verdicts,
first divergent tick, diagnostics, costs and evidence links. Reconcile
expected and observed case keys exactly once. List failures, blocks, skips,
interruptions, missing, duplicate and stale results separately. Require a
reviewed reason for each inapplicable cell. No mandatory gap can be hidden
by a passing child, retry or aggregate percentage.

Follow [delivery order](delivery.md#qualification-order). After N0-REG,
run the [stage 0 controls](runtime.md#before-the-first-session), including
the Rust scalar subset of 0B-REF. Run live Rust movement in stage 1.
On explicit resume after Stage 1 acceptance, verify the [SDK foundation](#sdk-foundation)
before building Stage 2 features.
Complete 0B-REF and N1 before closing N2 across all nine languages
in stage 3. Carry
R2–R4, 0B-LAB and 0B-CS evidence separately. Track all 99 C01–C11 language
pairs under CREATOR-01 and composition under CREATOR-02. These complement
the operation matrix. Repeat applicable cases on REL-01 and REL-02 artifacts
before LAUNCH-01 and retain the [compatibility evidence](acceptance.md#release-and-compatibility)
for V1-01. A missing future product stays open.
