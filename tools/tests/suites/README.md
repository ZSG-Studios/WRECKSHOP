# Registered verification suites

Use Xmake 3.1.3 or the reviewed workspace installation. The same task
routes Windows x64, Linux x64 and Apple silicon macOS. Host support in
source does not establish platform qualification. Keep the existing
[batch release rules](../../../markdowns/team.md#repair-batch-rule).

```sh
xmake ws test-list
xmake ws --offline test-suite discovery
xmake ws --offline test-case discovery/duplicate-qualification-row
xmake ws --offline test-batch 'discovery/duplicate-qualification-row,verification-contract'
```

Listing reads only direct registrations and their source metadata. It
does not import a suite, launch tools or count any case as executed.
An unported suite is visible and cannot be selected as a passing run.
The list also reports server groups that lack exact native registrations.
These groups overlap suite cases and are counted separately. The grouped
command refuses an incomplete mapping before starting its native harness.
Use a comma-separated ordered batch of exact names or `suite/case`.
Unknown, empty, repeated or overlapping selectors stop the entire plan
before execution. Running every case individually never earns a suite pass.
The reviewed names and counts live in `tools/tests/expected.json` under
`RequiredSuites` and `RegisteredCounts`. A new direct manifest appears in
the list immediately. Update both baselines when adopting it for qualification.
A registration describes a source path. It does not promise that a host has
the required fixture data, SDK, native bridge or executable.

The duplicate qualification control needs only Xmake and repository sources.
The discovery positive control and workspace membership checks also use
Git and a recorded offline Rust installation. Layout's language catalog
checks query the public Xmake list command. The nine native guest checks
require the pinned guest compilers, runtimes and worker. These checks cannot
substitute for a live client, server, renderer or multiplayer session.
The primary graphical session currently requires Windows x64. The live
movement stage and pin capture select Rust. Registration of nine guest
languages supplies no evidence of graphical parity across those languages.

## Inputs and target

Use `--test-inputs=path/to/input.json` before the command. The root object
maps selected suite names to objects with the owner's original input keys.
For example, `{"rendering-timing":{"ManifestPath":"path/to/manifest.json"}}`.
Use separate invocations when two selections need different input sets.
Pass command arguments such as `Program` and `Dependencies` as nonempty
strings or arrays of nonempty strings. All three startup inputs must be
present together.
Keep passwords, tokens and other secrets out of the command, input files
and evidence. Optional `--target-os` and `--target-arch` identify the target.
The detected host stays separate. Native runs require a matching platform.
Use `--inputs=path/to/input.json` for a non-suite command that accepts a
domain input object. Use explicit command flags for switches such as
`--fetch`, `--steam` and `--rebuild`. The native Linux compatibility command
uses the same core and the reviewed linker pair.
Select the original offline setting explicitly. A suite's own prerequisites
and evidence requirements apply even for focused runs.

| Suite | Inputs |
| --- | --- |
| launch-startup | A focused check requires a built command `Program`, Cargo tree `Dependencies` and fresh `Work`. The full suite can prepare its own inputs on a supported host. The compatibility subject is `startup blank`. |
| launch-trial-rust | Reviewed offline role selection. Full runs cover all roles. |
| native-world and full native-abi | Optional `KeepRuns` and `RunLabel` |
| native-guests | Optional `RunLabel`, `KeepRuns`, `Rebuild`. One guest means one shared worker exchange. |
| Focused native-abi | Original `RunId`, `ReceiptSha256`, plus `WorkerLogSha256` for worker checks. Evidence replay runs no new worker. |
| rendering-foundry | Approved Blender 5.3 executable in `Blender` |
| rendering-frames | Original `ValidationDirectory`, `BlankValidationDirectory`, `ControlValidationDirectory` and applicable `Role` |
| rendering-timing | `ManifestPath` for the performance manifest |
| build-linux-cpu | Qualified `Linker` and `LinkerSha256` |

On Unix the native Rendering analyzers, simulator, replacement and rejoin
readers also take `Linker`, `LinkerSha256` and optionally `SDKROOT` on
macOS in their own `--test-inputs` objects. A focused simulator or rejoin
control that finishes before native startup may omit the tools. For
`launch-fixtures`, supply them on the parent selection when it includes
native producers. Declarative producers receive no toolchain keys.

## Stopping a batch

The master prints a fresh run directory under `.data/validation/verification/`.
On a hold or cancellation create an empty `CANCEL` file there. The runner
checks this signal before each selection and case. It reads no chats or
private queue files. Use the active tool's supported cancellation for work
already in progress. A marker cannot interrupt an active native invocation.
Retain the plan, selection records, final result and per-case evidence.
Unstarted, blocked, skipped, diagnostic and interrupted work cannot pass.
Only the final `result.json` records batch completion. The `--diagnostic`
switch marks the batch and each completed selection as diagnostic. It
grants no permission to run. A role selected with
`--offline test-live-trial-rust <role>` retains role scope. Only the full
`launch-trial-rust` suite selects all three roles. The focused
`--offline test-server focused+<group>+<group>` command uses the independent
ordered counts and digests in `tools/tests/server-groups.json`. Select
`applied-input` separately. Passing an offline check or a worker fixture
supplies no live parity evidence.

The workspace `test` receipt must match the expected host inventory,
including executed and passed counts. Grouped `test-server` receipts also
bind ordered selectors and exact filters. Package commands `test-worker`,
`test-world` and ungrouped Unix `test-server` require a package receipt
with the exact host inventory, ordered cases and matching counts. Refuse an
unreviewed server inventory. `NativeServerUnitTestsByHost` selects the
server debug profile. It includes the common binary tests outside `client::`,
server groups and individual portable cases from mixed groups. Some group
names retain the original Windows suite name even when Rust compiles those
tests on both Unix hosts. Native execution remains separately qualified.
Keep these receipts separate from the registered
`native-rust-*` and `native-world` suites and from workspace acceptance.

### Host tools for launch and evidence readers

On Linux x64 and Apple silicon macOS, supply the reviewed host driver
with `--linker=<absolute-path> --linker-sha256=<64-hex-digits>` before
the command. macOS also accepts `--sdkroot=<absolute-SDK-directory>`.
Alternatively use a single `--inputs=<file.json>` object with `Linker`,
`LinkerSha256` and, on macOS only, optional `SDKROOT`. Choose one
source. The driver must match its digest. The same values reach Build
through `ctx.inputs`. They are never forwarded to the evidence parser.

This applies to `live-stage`, `live-pin-snapshot`, `live-pin-verify`,
`live-project-identity`, `live-pin-capture`, `live-performance`,
`live-frames`, `role-graph`, `play-client`, `play-server`, `run` and
`catalog`. Windows uses its pinned toolchain. Windows launch commands
can select an absolute `Git` executable. The rendering readers reject
this override. These options cannot
enable a cross-target execution or a graphical session on a new host.
Keep the reviewed scenario, hook and evidence arguments on their
original command lines. Pure comparison and review commands reject
unrelated toolchain options.

The same reviewed pair or flat `--inputs` object applies to
`test-live-fixtures`, `test-live-observations`, `test-live-performance`,
`test-live-simulator`, `test-live-rejoin` and `test-live-replacement`.
The master passes it only to selected native producers. These aliases
run offline fixtures. Windows uses the installed tools and the fixture
aliases reject a Git override.

For `live-session`, Launch requires Daybreak's reviewed provider, including
the private helper and role build pins. Layout checks the source handoff
without starting the adapter. The command parser recognizes
`GameplayZero`, `GameplayImpaired` and `ContactDenial`, but collection
remains held. Trial staging and pin capture retain separate checks.

## Isolated validation

The primary Xmake route accepts `--inputs=<file.json> validation-lifecycle`
with `action` set to `init`, `consume`, `recover` or `complete`. The aliases
are `init-slot`, `slot-consumer`, `recover-slot` and `complete-slot`.
The [lifecycle owner](../../pipeline/domains/build/lifecycle.lua) validates
the original scope, job, capacity, phase and recovery inputs. Its Rust
helper retains admission, locking, step logs, teardown and recovery.

`ws-slot` is an internal child task. The host backend must support
the exact command from the active slot. The task checks the ticket, job,
registration, scope digest, running step, log and isolated directories.
Never launch it by hand or clear slot variables to use the primary task.
The Rust supervisor supplies normalized arguments and an immutable step
request. The child checks the request digest before calling Build's
`run_slot(ctx)` and requires the matching begin and finish records.
The subordinate `ws-slot-fixture` task is limited to case-owned copies
under a running layout step. It keeps the original owner and cancellation
signal. Neither child is an alternative public launcher.

Each action takes `slot` and only its own fields, plus any host tool
input supported by Build. Use `job`, `phase`, `peak`, `floor` and
`scopeSha` for initialization, `job`, `argv` and optional boolean `last`
for consumption, `scopeSha` for recovery and both `scopeSha` and
`planSha` for completion. The child receives no external suite inputs.
A validation slot, job, data path or step in the environment rules out
the primary task. Optional run labels use up to 40 lowercase letters,
digits and single internal hyphens. Avoid labels Xmake converts to
booleans (`y`, `yes`, `true`, `n`, `no`, `false`).

### Host capabilities

Windows x64 has source routes for all nine commands. Linux x64 and
Apple silicon macOS delegate to Build's `slot_supported(arch, command)`.
The lifecycle query omits the command. It does not authorize a consumer.
On those Unix hosts the only supported consumers are `["setup"]` and
`["doctor"]`, each optionally prefixed by `"--offline"`. Both are always
offline. A missing backend or unsupported command stops the request before
consumption. Recovery and completion use their own checks. Unix host
qualification remains deferred.

Put `Linker` and its uppercase `LinkerSha256` in the parent Unix
`--inputs` JSON for the native lifecycle helper. Initialization and
consumption also require the matching `SDKROOT` on macOS. The approved
scope's `slotTools` binds the slot, job, phase, checkout, host, architecture,
toolchain descriptor and reviewed Xmake, Git, tar and linker paths and
digests. On macOS it also binds `sdkRoot`. Build checks the scope and
offline cache. The child accepts no tool overrides. Setup needs staged
archives for a fresh installation. Doctor needs a sealed setup receipt.
The finish record must bind the current step and the digest of
`validation/toolchain/<command>/<step>/result.json` inside that slot.

### Catalog, startup and layout

For catalog, use an argument array such as
`["--offline","catalog","movement-rust"]` or omit the item to list
the catalog. For startup use `["--offline","startup","blank"]`.
The master checks the selected expectation and registration before
consumption and again inside the child. Launch checks the running job
and step and keeps the supervisor and captures under the selected
workspace. Startup requires the entire 40-case suite.

Isolated `layout` runs all 16 layout and 92 discovery cases. The master
checks the registrations and provider interfaces before consumption.
Backlog binds `guest-timeout` to that run and the admitted Xmake image.
Only the two fixed worker scripts may start. Each requires matching
stream digests and confirmation that the process was reaped. The
missing-worker control must produce no process log. Backlog separately
binds `receipt-refused-abi`, `receipt-refused-world` and `check-missing-target`.
Launch binds the copied `receipt-refused-startup` fixture to its discovery
parent and plan. When full lifetime accounting is unavailable, the fixture
first requires the full alias to fail at the lifetime gate. Only then does
it use the copied `refusal-input.json` with `--test-inputs` for the single
`launch-startup/leftover-process` refusal. The synthetic input values and
file digest are checked. This path cannot authorize a full startup or
enable an unsupported isolated layout.

Build binds the read-only checkout and seven copied Cargo manifests to
their active cases through `core.build.metadata_env` before creating
Cargo paths. Only the case directories can hold their Cargo homes and
targets. Discovery's synthetic ABI stream exercises both test harnesses
and the separate normal worker image, including missing, duplicate and
displaced image refusals. A fixture result cannot authorize a slot or establish
runtime parity.

## Register a suite

Use one direct folder named for the lower-kebab suite. In `suite.json`
declare exactly one source per independently selectable behavior.

```json
{
  "schema": 1,
  "name": "example-suite",
  "coordinator": "run.lua",
  "cases": [{"id":"reject-empty-input","file":"cases/reject-empty-input.lua"}]
}
```

Use forward slashes, contained paths and existing nonempty sources. A case
file can hold declarative JSON or an executable Lua assertion. Each case
owns its behavior. Keep fixtures shared outside `cases/`. For native cases
preserve the native source path, exact selector and checked output. Keep
the original expected counts, negative controls, role, pins and time order.
A focused case must never run the old full suite and filter its summary.

The Xmake-importable `run.lua` exports `run(ctx)`. All input keys are
`root`, `suite_dir`, `name`, `cases`, `scope`, `inputs`, `work_dir`,
`offline`, `host`, `target`, `host_arch`, `target_arch` and `cancelled`.
The three directories are absolute. Selected rows retain their relative
`file` values in manifest order. `cancelled()` returns a boolean. The
shared helper creates a fresh directory per case and requires literal
`true` from a successful check. It records each completion.

```lua
function run(ctx)
    local runner = import("core.runner", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
    return runner.run_cases(ctx, function(row, source, work_dir)
        local check = import(path.basename(row.file), {
            rootdir = path.directory(source), anonymous = true, nocache = true
        })
        return check.check(ctx, row, work_dir)
    end)
end
```

For JSON cases use `core.data.read(source)`. A custom native coordinator
must check cancellation before every case, retain partial evidence, raise
on omissions or failures with suite, case and source, and return exactly
one complete result with the following shape.

```lua
{suite=ctx.name, scope=ctx.scope, result="pass",
 cases={{id=row.id, file=row.file, result="pass"}}}
```

Scope is `case` or `suite`. Return rows in the selected order. When using
`ctx.on_case`, report every row once in that order. Supplied run IDs
must match `ctx.run_id`. The master rechecks source pins and cancellation
before publishing a selection. Keep diagnostics separate. Native receipts
govern external artifacts. Avoid host switches in case files. Use the
shared platform resolver and dedicated host backends. Git revision
`305459cd8e103b65a2d7c4fe1e402a0e373acfe4` preserves the retired scripts
and data for rollback. Their historical results do not qualify the current suites.
