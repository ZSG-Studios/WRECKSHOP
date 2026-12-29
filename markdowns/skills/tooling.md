# WRECKSHOP tooling

Apply the [repair batch rule](../../markdowns/team.md#repair-batch-rule) before any test. Examples do not grant execution authority.

Run commands from the verified repository root on local `main`. Read the
[project rules](../../AGENTS.md), current `.data/team/Queue.md` and the
relevant owner handoff before changing shared tooling. Identify the actual
writable paths, pinned inputs, process owners and resource demand. Run compatible
jobs in parallel with disjoint outputs. Reserve machine-wide quiet only for
a named performance measurement. During a freeze, prepare an ignored patch.

## Find the owning route

The Windows entry point is [tools/xmake.ps1](../../tools/xmake.ps1).
It selects this checkout and bootstraps the pinned local Xmake. Task parsing
and dispatch live in [xmake.lua](../../xmake.lua); most workspace tasks
reach [tools/wreckshop.ps1](../../tools/wreckshop.ps1). Follow the actual
task branch before changing a lower-level script. Keep new supported tasks
reachable through Xmake and verify option forwarding and rejected options.

Read only the relevant implementation:

- Setup and compiler pins: [setup.ps1](../../tools/windows/setup.ps1),
  [packages.psd1](../../tools/windows/packages.psd1),
  [rust.psd1](../../tools/windows/rust.psd1) and
  [toolchain.ps1](../../tools/windows/toolchain.ps1).
- Process environment and Cargo routing:
  [workspace.ps1](../../tools/workspace.ps1) and
  [cargo.ps1](../../tools/cargo.ps1).
- Addon selection and build receipts:
  [catalog.psd1](../../tools/addons/catalog.psd1),
  [build.ps1](../../tools/addons/build.ps1) and
  [runs.ps1](../../tools/runs.ps1).
- Separate client/server builds and published program paths:
  [roles.ps1](../../tools/live/roles.ps1).
- Expected checks, input discovery and existing test routes:
  [expected.psd1](../../tools/tests/expected.psd1),
  [discovery.ps1](../../tools/discovery.ps1) and
  [target.ps1](../../tools/tests/target.ps1).

## Choose the smallest relevant command

Options precede the Xmake task. These commands assume Windows x64 and
populated caches; first-time preparation uses `./tools/xmake.ps1 setup`
online under the current assignment. See [setup](../../README.md#windows-x64)
and [addon commands](../../markdowns/wasm.md).

| Purpose | Command from the root |
| --- | --- |
| List addon languages and profiles | `./tools/xmake.ps1 --offline list` |
| Verify the installed toolchain | `./tools/xmake.ps1 --offline doctor` |
| Check layout after a path change | `./tools/xmake.ps1 layout` |
| Build the locked workspace | `./tools/xmake.ps1 --offline build` |
| Test the locked workspace | `./tools/xmake.ps1 --offline test` |
| Server timing on the primary Windows workspace | `./tools/xmake.ps1 --offline test-server timing` |
| Multiplayer trace comparator | `./tools/xmake.ps1 test-live-compare` |
| Build and check one addon | `./tools/xmake.ps1 --offline check-addon movement-rust` |
| Check selected languages | `./tools/xmake.ps1 --offline --language=rust,cpp check` |
| Check all nine movement addons | `./tools/xmake.ps1 --offline check` |
| Build the graphical client | `./tools/xmake.ps1 --offline build-client` |
| Build the headless server and required tools | `./tools/xmake.ps1 --offline build-server` |

When an assigned change adds or moves source required by the layout check,
verify each exact path once in [`tools/tests/expected.psd1`](../../tools/tests/expected.psd1)
against the composed changes. Check the affected missing-path diagnostic and
leave command and case selections alone unless the change requires them.

Substitute the exact manifest addon ID for a single-package check. `list`
lists languages, not every Xmake task. `doctor` validates installed files;
it is not a cheap command-listing operation. Builds, tests and setup still
require the assigned capacity and execution scope. Linux qualification is
currently deferred; do not start it as a routine readiness check.

## Reuse work without changing what a result proves

Keep compatible commands on the same warm checkout and let Cargo determine
freshness. The primary output is `.data/build`; Cargo's download cache is
`.data/cache/cargo`, portable installations are under `.data/tools`, and
archive downloads are under `.data/cache/downloads`. Keep system PATH unchanged.
Do not create a cold validation slot or clear caches to diagnose an ordinary
compile failure. Clean bootstrap qualification is a separately assigned task.

`--rebuild` applies to `addons` and `check` and forces shared addon runtimes
to recompile. It is not a general Cargo clean option. The runtime cache in
`Get-RuntimeModule` checks its recorded inputs and module bytes. Editing
`tools/addons/build.ps1` changes that runtime input key, even for a receipt-only
edit; account for the resulting C#/Luau rebuild in the next authorized check.

Follow the existing role builder when producing client and server images.
It preserves separate published paths and the server's feature set while
reusing compatible intermediate output. Do not invent a second target folder
or copy a prior executable to bypass Cargo's result.

## Prove an overhead fix

For [slow repairs](../../markdowns/team.md#when-a-repair-is-taking-too-long),
separate failure-to-edit from edit-to-verdict. Measure launch, build and
test intervals on matching inputs. Account for gaps between owners.
Prepare the next check while waiting. If preflight prevented execution,
repair it within scope and return unstarted checks to the batch.
Prepare against the latest released input closure. When the writer hands off,
compare the actual current inputs and outputs with that closure. Retain older
pins as history and treat any missing or changed current pin as unresolved.
For Windows process preflight, pass the completed census to the
[diagnostic helper](../../tools/workflow/process-preflight.ps1). Record its
sanitized decision and stop on blocked or malformed output. A clear decision
advances to the caller's ordinary resource and ownership checks.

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

Use the [run helpers](../../tools/runs.ps1) and
[run-history layout](../../markdowns/organization.md#run-history) for new
evidence. Preserve failed attempts. Record the revision, relevant working
changes, candidate/input hashes, focused positive and negative results, and
remaining integration checks in the assigned handoff. Obtain an independent
review before adoption; distinguish a prepared patch from an integrated fix.

For mixed-line-ending patches, let `git diff --output=<absolute-path>` write
the patch directly to a fresh file. Keep diagnostics separate and avoid text
capture or rewriting patch bytes. A no-index comparison exits `1` for an
intended difference. On isolated copies, verify the expected preimage and
compare exact hashes after strict forward, inverse and reapply. If context
does not match, preserve the refusal and regenerate against the actual bytes.
