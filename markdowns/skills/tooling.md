# WRECKSHOP tooling

Apply the [repair batch rule](../../markdowns/team.md#repair-batch-rule) before any test. Examples do not grant execution authority.

Run commands from the verified repository root on local `main`. Read the
[project rules](../../AGENTS.md), current `.data/team/Queue.md` and the
relevant owner handoff before changing shared tooling. Identify the actual
writable paths, pinned inputs, process owners and resource demand. Run compatible
jobs in parallel with disjoint outputs. Reserve machine-wide quiet only for
a named performance measurement. During a freeze, prepare an ignored patch.

## Portable pipeline

Use the [root task](../../xmake.lua) as `xmake ws [options] command [subject]`.
The command selects an approved implementation. Keep first-party setup,
builds, packaging, tests and validation usable without a Windows shell,
PowerShell data files, machine-specific paths or an existing installation
under `.data/`. These are migration requirements. Use the
[ownership map](../testing.md#first-party-ownership-map) to trace remaining
dependencies before relying on a command.

| Responsibility | Source under `tools/pipeline/` |
| --- | --- |
| Identify host and target | [core/platform.lua](../../tools/pipeline/core/platform.lua) and `backends/<os>/platform.lua` |
| Discover, select and reconcile tests | [core/runner.lua](../../tools/pipeline/core/runner.lua) and the [registry](../../tools/pipeline/core/registry.lua). See [regular routing](../testing.md#first-party-ownership-map). |
| Setup, doctor, pinned inputs, caches, build and package | [core/build.lua](../../tools/pipeline/core/build.lua) and `domains/build/` |
| Process lifetime, role execution and live commands | [core/launch.lua](../../tools/pipeline/core/launch.lua) and `domains/launch/`, consuming Build's published artifacts |
| Shared checks and fixtures | `domains/<lane>/` with [individually selectable tests](../testing.md) |
| Host facilities | `backends/windows/`, `backends/linux/`, `backends/macos/` with additional bindings in `<lane>.lua` only as needed |

Resolve identities once with `resolve(root, host, target, host_arch, target_arch)`.
Use `windows` and `linux` with `x86_64`, and `macos` with `aarch64`.
`arch` aliases `target_arch`. Run tool binaries for the host. Select the
artifact, executable suffix and ABI for the target. A platform descriptor
cannot establish a usable SDK, supported cross-build or permission to
execute an artifact. Reject unsupported combinations and missing bindings
before dispatch. Never substitute the current machine for a requested target.
Prepare all three source paths now. Verify Windows x64 first. Defer Linux
x64 and Apple silicon macOS execution to their own qualification.

Import Lua modules relative to the verified absolute root. Pass build and
launch `run(ctx)` the root, normalized identities and architectures, command,
ordered `args`, boolean `offline` and decoded `inputs`. Use explicit argv
and checked exit status. Never evaluate a command from data. Share pipeline
data as JSON. Keep Cargo and creator package manifests in their native
formats. Put native tools, stateful multiplayer checks and runtime operations
in Rust. Use isolated tool manifests with their own `[workspace]` or an
existing owning crate. Keep tool dependencies out of game packages. Use
Python only for Blender asset work. Language compilers and locked site
dependencies remain specific to their consumers.

## Bootstrap and transition

Follow the actual [entry](../../tools/pipeline/core/entry.lua). It handles
`test-list`, `test-suite`, `test-case` and `test-batch` directly. The
[command table](../../tools/pipeline/core/commands.lua) expands aliases
and routes other commands to a provider. For example, `layout` requests
both `layout` and `discovery`. Setup and package commands need the build
provider. Catalog, run and live commands need the launch provider.
Check that the provider and its specific handler exist before relying on
a menu entry. A missing provider or unimplemented handler blocks that step.

1. Start in a full Git checkout with Git and an independently verified
   Xmake 3.1.3 outside the install destination. A minimum version cannot
   identify the distribution. Follow [Build's host prerequisites and pins](../../tools/pipeline/domains/build/README.md#bootstrap).
   The Apple silicon Rust manifest supplies neither Xmake nor the Apple SDK.
   Keep tools and generated state under the appropriate host data root.
   For the primary Windows task set process-local `XMAKE_GLOBALDIR` to
   `.data/cache/xmake` and `XMAKE_CONFIGDIR` to `.data/build/xmake`, using
   absolute paths from this checkout. Restore the prior settings on exit
   and keep system PATH intact.
2. Check the actual project directory, especially in a nested checkout.
   Use `xmake ws -P <absolute-root>` to bind the task to that checkout.
   Trace the selected menu branch through imports, input catalogs and
   subprocesses. Missing setup, pin or host support blocks that route.
   Keep unverified legacy inputs for comparison. Never silently fall back
   to a script, a different compiler, a network download in offline mode
   or another machine's evidence.
3. Use the [rollback snapshot](https://github.com/ZSG-Studios/WRECKSHOP/tree/305459cd8e103b65a2d7c4fe1e402a0e373acfe4/tools)
   for historical PowerShell and PSD1 inputs. Keep original receipts intact.
   Leave retired files out of the active tree. When replacing a tool, remove
   superseded callers, update inventories and guides, and record parity gaps
   in the same change.
   Use the [isolated lifecycle](../organization.md#validation-scope-and-recovery)
   for a selected step on an eligible host. It requires a working primary toolchain
   and locked helper inputs. The controller supplies child paths and
   admission records. Never enter a child task directly.
4. Preserve each old selector, input name, pin check, refusal and receipt.
   A compatibility command may forward to the shared implementation.
   A shared implementation must never require the adapter. Retire old
   producers only after tracing callers and preserving independent rollback
   evidence. Record unresolved parity in the owning issue folder.
   Never remove a held input or repurpose a prior receipt.

## Choose the smallest relevant command

Place options before the command. These examples identify the intended
route. Check availability in [Xmake](../../xmake.lua) and the selected
module before use. A listed name, imported file or direct script result
leaves [end-to-end coverage](../plan/audit.md#build-readiness) open.

| Purpose | Command from the root |
| --- | --- |
| Discover registered tests without Cargo, Blender or an SDK | `xmake ws test-list` |
| Check one inherited coverage refusal with Xmake and source | `xmake ws --offline test-case discovery/duplicate-qualification-row` |
| Select one comparator control | `xmake ws --offline test-case gameplay-compare/wrong-recipient-tick` |
| Check layout and discovery after a path change | `xmake ws --offline test-batch layout,discovery` |
| List languages and profiles | `xmake ws list` |
| Provision staged inputs and check installed files | `xmake ws --offline setup` then `xmake ws --offline doctor` |
| Build or test the locked workspace | `xmake ws --offline build` or `xmake ws --offline test` |
| Select an addon or language set | `xmake ws --offline check-addon movement-rust` or `xmake ws --offline --language=rust,cpp check` |
| Check all nine movement addons | `xmake ws --offline check` |
| Build a graphical client or headless server | `xmake ws --offline build-client` or `xmake ws --offline build-server` |

For non-suite commands use `--inputs=<file.json>` where supported.
The [installer](../../tools/pipeline/domains/build/installation.lua)
checks staged archives. To include the locked workspace and standalone
helper dependencies in setup, use a local JSON file containing
`{"PopulateCargo":true}`. With staged caches run
`xmake ws --offline --inputs=<file.json> setup`. For authorized downloads
use `xmake ws --fetch --inputs=<file.json> setup`. Without that input
`--fetch setup` can retrieve tool archives but leaves Cargo cache preparation
to the operator. Never mix `--fetch` with `--offline` or `doctor`, or put
`Fetch` in JSON. Upstream fetch is separate.

Supply reviewed `Linker` and `LinkerSha256` for native Unix work and
`SDKROOT` on Apple hosts when needed. For supported launch and reader
commands choose either [host flags or domain inputs](../../tools/tests/suites/README.md#host-tools-for-launch-and-evidence-readers).
Use [Linux CPU inputs](../../tools/linux/README.md#shared-workspace-route)
for that subset. Linux x64 and Apple silicon macOS limit
[isolated consumers](../organization.md#native-unix-slots) to setup and
doctor. Their Launch bindings exclude graphical live sessions, full startup
lifetime checks and the trial Rust route. Keep native qualification separate from source
availability. Never reuse another host's artifacts.

Use [test selection](../testing.md) for batch inputs and evidence. Compare
moved paths, menu options and selectors with the independent expected
inventory, including a missing-path refusal. Confirm each affected case
reaches the intended source once. Keep setup, builds and tests within the
current release. A first online download and a cache-only bootstrap require
different evidence.

## Reuse work without changing what a result proves

Reuse compatible builds in one checkout. Verify [Cargo freshness](#cargo-freshness)
before crediting a reused executable.
On Windows the primary output is `.data/build`. Cargo's download
cache is `.data/cache/cargo`, portable installations are under `.data/tools`
and archive downloads are under `.data/cache/downloads`. The Linux and
macOS build backends use `.data/linux/` and `.data/macos/` respectively.
Check the actual output and tool locations for each native helper and
guest compiler. Keep system PATH unchanged.
Do not create a cold validation slot or clear caches to diagnose an ordinary
compile failure. Clean bootstrap qualification is a separately assigned task.

On `addons`, `check` and `check-addon`, `--rebuild` must force the selected
shared addon runtimes to recompile. Keep general Cargo outputs intact.
Check the [cache rules](../../tools/pipeline/domains/build/freshness.lua)
and each runtime builder's actual inputs, tool identities and produced bytes.

Use the role builder's distinct client, server and trial publications.
Check [Build's helper handoff](../../tools/pipeline/domains/build/README.md#handoffs)
for the sibling image, source and tool provenance, role receipt and
native harness copy. A live session requires an independently reviewed
image digest and Daybreak's provider before each role start. Preserve the
server feature set and reuse only compatible intermediate outputs.

### Bevy build reuse

Use the existing compatible Cargo target and build directory for the
selected role. Check the toolchain, target triple, profile, features,
compiler flags and dependency inputs. Let Cargo rebuild affected units.
Preserve reusable Bevy artifacts when game code, a helper or a receipt
changes. A new run ID needs fresh evidence and can reuse a warm compiler
cache. Never clean the target or change its location merely to retry.

Before using an empty target, record the reason in the existing handoff.
Valid reasons include a missing or incompatible cache, a required clean
qualification, or a test whose runner requires isolation. Keep separate
role publications and exclusive writers. Group compatible cases under
one approved build where the runner supports it. Never override a required
fresh target, skip a required test or substitute another profile's binary.

Use Cargo's artifact records or compile logs to check actual reuse when
available. Report Bevy compilation separately from game compilation,
linking and packaging. If an unchanged build recompiles Bevy, investigate
the target and build directories, changed inputs and cache cleanup before
repeating it. Apply [Cargo freshness](#cargo-freshness) to the executable
and its inputs independently of cache reuse.

### Cargo freshness

Cargo decides which units to rebuild. Before crediting a cached native
executable, connect the selected unit and its compiled inputs to the image
actually run. Use the runner's existing content hashes and build records.
A copied source can retain an older timestamp. Cargo's `fresh=true` and
a clean comparison of the files before and after the test do not prove
which version was compiled.

If that link is missing, keep the old result with its original inputs.
Rebuild the affected unit with the current inputs and verify the selected
executable before rerunning the affected checks. Preserve unrelated caches
and results. For a freshness repair, change a fixture's behavior while
keeping file length and timestamp fixed. Verify that the changed program
runs, then repeat unchanged and verify reuse of the same artifact.

## Prove an overhead fix

For [slow repairs](../../markdowns/team.md#when-a-repair-is-taking-too-long),
separate failure-to-edit from edit-to-verdict. Measure launch, build and
test intervals on matching inputs. Account for gaps between owners.
Prepare the next check while waiting. If preflight prevented execution,
repair it within scope and return unstarted checks to the batch.
Prepare against the latest released input closure. When the writer hands off,
compare the actual current inputs and outputs with that closure. Retain older
pins as history and treat any missing or changed current pin as unresolved.
For Windows process preflight, use the normally approved interactive desktop
in a nonzero Windows session with unchanged privileges. Collect a fresh,
complete census in that same session. Keep it private and in memory, identify
the exact operator once, and match the declared count to the rows sent to
[Launch's decision function](../../tools/pipeline/domains/launch/preflight.lua).
Encode compact JSON as strict UTF-8 without a BOM. Include exactly one final
LF in the same buffer, write it to stdin once, and close stdin for EOF. Without
the LF, the pinned Windows TBox reader can discard the final partial chunk.
Verify the exact seven-field decision tied to this launcher invocation and
retain only its sanitized result. Stop on missing or uncertain visibility,
blocked or malformed output, or a decision that cannot be verified. A clear
decision advances to the caller's existing resource and ownership checks.

Count the operations at the actual call site before optimizing. For receipt
collection, select the language's compiler/linker before probing versions;
preserve the compiler and linker fields, argv and explicit missing values.
An inert stub can count calls and compare these outputs without launching
compilers. Preserve a negative control that detects a missing required field.
Report such evidence as function-level checks, not a measured build speedup.

For setup or cache changes, distinguish required integrity work from duplicate
work. Keep archive verification, compiler checks, lifecycle ownership and
retention protections with Daybreak when they are the affected mechanism.
Do not introduce a timestamp-only shortcut or weaken a failed-input check.

Use the [run-history layout](../organization.md#run-history) for raw
evidence and preserve failed attempts. Record the revision, relevant working
changes, candidate and input hashes, focused results, and remaining integration
checks in the [owning issue folder](../team.md#issue-records). Use the handoff
for pickup, release and evidence pointers. Obtain an independent review before
adoption and distinguish a prepared patch from an integrated fix.

For mixed-line-ending patches, let `git diff --output=<absolute-path>` write
the patch directly to a fresh file. Keep diagnostics separate and avoid text
capture or rewriting patch bytes. A no-index comparison exits `1` for an
intended difference. On isolated copies, verify the expected preimage and
compare exact hashes after strict forward, inverse and reapply. If context
does not match, preserve the refusal and regenerate against the actual bytes.

## Windows launch failures

Check the project path even when the query exits zero. Require at least
one non-whitespace character in every supplied review or evidence path.
For rollback evidence from the PowerShell adapter, preserve the original
project query and task exit codes. A successful project query alone cannot
establish the task's result.

For a supervised diagnostic, check a complete Windows process inventory
including the operator itself, then check the same port passed to the
launcher. Keep incomplete inventory separate from an executed failure.
Apply the [invocation check](../team.md#invocation-check) before each start.
An expired session clock blocks a new role. Keep the authored tick limits
and use only the remaining pre-anchor lead for the selected A checkpoint.
Record the original H11 A script path and digest in the local plan for
the terminal input check. Keep H11 evidence separate from Full.

Capture the launcher process exit, original session result and operator
exit separately. A missing or failed required receipt rules out success.
Keep the first failure visible if log disposal, image release or publication
also fails. Report unresolved cleanup separately from process exit.
Retain partial records for review. A diagnostic never grants acceptance.

Use [launch-preflight](../../tools/tests/suites/launch-preflight/)
for synthetic process inventory decisions and
[launch-terminal](../../tools/tests/suites/launch-terminal/)
for cleanup and publication failures. Trace other affected checks through
`layout`, `test-validation-lifecycle`, `test-live-observations`,
`test-live-fixtures` and `test-live-trial-closure` as applicable.
A live diagnostic needs its own MAIN release and matching original inputs.
