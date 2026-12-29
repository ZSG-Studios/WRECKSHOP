# Native build entry points

Use the root `xmake ws` task in a full Git checkout. Windows x64 is the first
qualification host. Linux x64 and Apple silicon macOS have source support
pending native qualification. A host never claims a run for a different OS
or CPU. Preserve the [rollback snapshot](https://github.com/ZSG-Studios/WRECKSHOP/tree/305459cd8e103b65a2d7c4fe1e402a0e373acfe4/tools),
caches and evidence until a separate parity decision. The execution hold applies to the examples below.

## Bootstrap

Start with an independently supplied, verified Xmake 3.1.3 and Git. Neither
Cargo nor a guest SDK is needed for `xmake ws test-list` or `xmake ws list`.
An initial Xmake installation must exist outside the installation directory it
will populate. The project does not install system packages or change PATH.

| Host | Local prerequisites | Data root |
| --- | --- | --- |
| Windows x64 | Git for Windows in a directory free of compiler shims, system tar with zip and xz support, certutil for SHA-512 archives, system curl for authorized downloads | `.data` |
| Linux x64 | Git, tar with xz, a qualified native compiler driver and glibc development files | `.data/linux` |
| macOS arm64 | Git, tar with xz, Apple command line tools and the approved SDK with an absolute native compiler driver | `.data/macos` |

Stage the exact archives in `cache/downloads` below the host data root.
Windows uses [packages](../../backends/windows/packages.json) and
[Rust components](../../backends/windows/rust.json). FileName overrides
the URL basename. Linux uses [its distribution pins](../../backends/linux/toolchain.json).
On macOS, stage the [pinned Rust channel manifest](../../backends/macos/toolchain.json)
and the exact xz archives it identifies for Cargo, rustc, the host standard
library and the Wasm standard library. Missing pins or stale bytes stop setup.

1. Run `xmake ws --offline setup` with the staged archives. Only an explicit
   authorized `xmake ws --fetch setup` may download missing archives.
2. Run `xmake ws --offline doctor` to check installation records and Rust host
   and release. A failed replacement preserves the previous directory.
3. Supply the matching Cargo registry and Git caches in `cache/cargo`
   (Linux uses `cargo`). To include locked Cargo fetches in setup, put
   `{"PopulateCargo":true}` in a local JSON file and pass
   `--inputs=<file.json>` before `setup`. The operation is offline unless
   `--fetch` was selected. Fetch covers all locked targets for the workspace,
   both build helpers, the launch supervisor, rendering, gameplay sessions
   and the private-files helper.
   Cargo requires no prior project compilation.
4. On Unix supply `Linker` and `LinkerSha256` in the command input file
   for native work. The driver must be a reviewed absolute path with the
   matching digest. Apple hosts may also supply `SDKROOT`. For suites,
   use a JSON object keyed by suite name with `--test-inputs=<file.json>`.
   [Linux CPU details](../../../linux/README.md) include the paired CLI flags.

The Windows install records cover the compiler, Zig wrappers, native linker
and guest SDKs. Wrapper records include the Rust inventory digest. Older
wrappers require an admitted offline setup before doctor can accept them.
Additional native guest SDKs without a built-in host archive
require independently provided `GuestToolRecords` SHA-256 values for
their .record files. Place each SDK below the host tools directory as
described by the [shared guest resolver](../backlog/common.lua). Website
builds additionally need the pinned Node installation and npm cache.
The built consumer closure requires nine current exports and a qualified
Windows compiler and linker inventory.

## Commands and evidence

- `xmake ws --offline build` checks the game, worker and managed packer.
  `--steam` also selects Steam for the test catalog. Role commands isolate
  client, server, incompatible client and gameplay trial outputs.
  Role receipts bind the Cargo sources, engine identity and build inputs
  before compilation and again at publication and handoff. Build the
  normal server before reusing its worker for a trial. Changed receipts
  require a new stage and independent review of the affected pins.
- `xmake ws --offline addons` builds the nine movement packages.
  `xmake ws --offline package movement-rust` exports one package.
  `xmake ws --offline check-addon movement-rust` also runs its shared worker.
  `check` runs the matrix. Use `--language=rust,c` before `check` for a
  subset or `--rebuild` to ignore cached outputs. A guest pass says
  nothing about client, server or live session acceptance.
- `xmake ws --offline test-case build-cache/guest-tool-failure` selects
  one negative control. `xmake ws --offline test-suite build-cache` runs
  its complete inventory. `test-batch` takes comma-separated selectors.
- `consumers-built` records a complete built closure. `consumers` checks
  source coverage and current closure evidence. `stale` reports retained
  evidence. `notices` and `website` keep validation separate from
  regeneration and publishing.
- Validation tickets, approved scope digests, registered ownership, per-step
  logs, reservations and review of the cleanup plan remain mandatory.
  Only the lifecycle consumer calls `ws-slot`. A selected step must bind all
  writable paths to its active registered slot or stop.

Inspect per-run logs, testing directories and validation records under
`.data`. A focused case, a partial record and an interrupted claim cannot
substitute for a complete suite. No command listed here grants execution
approval or records platform qualification.

## Handoffs

### Cleanup approval

The native [slot lifecycle](lifecycle-native/src/slots.rs) reads the exact
reviewed `<slot>.scope.json` bytes from `.data/tmp/validation-lifecycle`.
Bind the original `slot`, `job`, `phase`, `mode`, owned `roots` and
`retain` exclusions before allocation. Keep the approval and the original
uppercase `scopeSha`. The operator must establish that every consumer has
exited before recovery. A digest identifies bytes and cannot establish
that review took place.

| Reviewed scope | Final consumer or recovery |
| --- | --- |
| `"mode":"preview"` | Record the proposed plan and retain the reservation. Completion cannot remove files. |
| `"mode":"apply"` with no review flag | Use only with explicit advance authorization to remove generated files in these roots. Automatic cleanup is limited to the fresh, verified plan generated under this lock. |
| `"mode":"apply","requirePlanApproval":true` | Retain every file and the reservation until separate plan review. The legacy adapter refuses this scope. |

An existing plan or interrupted teardown always needs separate review for
application. A pending marker cannot replace the plan or its approval.
Preserve `<slot>-terminal.json`, the log, `<slot>.plan.json` and any pending
or exception records. A held consumer keeps its own exit code and reports
`teardown.status` and the proposed `planSha`. A failed consumer with
`retained-hold` also returns `teardown.exceptionPath` for the retained
inventory. Its exit remains a failure. For an interrupted job use
`recover` with the original `scopeSha`. When the result is
`awaiting-plan-approval`, have the exact plan independently reviewed. Only
then supply `complete` with the same slot, original `scopeSha` and separately
released `planSha`, including after a restart. Never feed the proposal
directly to completion. A missing or changed approved plan, file, owner
or scope stops cleanup. Retained or unresolved boundaries hold capacity
until reconciled. The original consumer outcome remains in the terminal
record.

### Selected Unix installation

The Linux x86_64 and macOS aarch64 providers support only offline `setup`
and `doctor` in an isolated slot. Their platform execution remains deferred.
The bootstrap needs the independently installed host toolchain, verified
Xmake and the locked lifecycle helper's offline Cargo inputs. For
`init` and `consume`, supply the reviewed `Linker`, `LinkerSha256` and,
on macOS, `SDKROOT` in the parent inputs. Include a separate `slotTools`
object in the approved scope with these exact fields.

| Field | Reviewed value |
| --- | --- |
| `schema`, `slot`, `job`, `phase`, `ownerRootSha256` | Schema 1, ticket identity and the SHA-256 of the normalized absolute checkout root |
| `host`, `arch`, `toolchainSha256` | Host and architecture above and digest of that backend's `toolchain.json` |
| `xmake`, `git`, `tar`, `linker` | Each has an absolute `path` and uppercase `sha256` for an ordinary single-link executable outside checkout data. The first three names must be `xmake`, `git` and `tar`. Linux also checks the pinned Xmake bundle. |
| `sdkRoot` | Only macOS uses this field. It must match the reviewed absolute Apple SDK directory. |

The cleanup roots must cover `tools/rust`, `tools/staging`, `build/xmake`,
`cache/cargo`, `cache/xmake` and `cache/xdg` without retained overlaps.
After registration, use only approved, job-local offline seeds in
`cache/downloads` under the selected slot. Include the four Rust archives
from bootstrap and retain the pinned channel manifest on macOS through
doctor. The missing-archive negative control must reach the selected step
for its failure record. First-download qualification is separate.

The controller seals `validation/toolchain/<command>/<step>/result.json`
in the active slot. Doctor and warm setup require that slot's completed
setup, installed inventory and original tool identities. An omitted pin,
incompatible native host or unsupported product command cannot acquire a
step. Unix product routes still require the corresponding qualified SDK,
product and runtime providers. Cleanup recovery uses the host bootstrap
and the original scope even if selected tools are no longer available.

The primary workspace and role packages build `wreckshop-private-files` from
the locked Daybreak manifest. Its implementation stays with Daybreak. The
checked sibling and `privateHelper` receipt bind the executable, Rust compiler,
linker, manifest, lockfile, imported sources and build rules. Native game tests
get their own sibling in the selected Cargo target's `debug/deps` directory
and retain `private-files.json` beside the Cargo log. Standalone play reads
the role's `.build.json` and passes `WRECKSHOP_PRIVATE_HELPER_SHA256` through
the child environment only. A live provider calls
`core.build.private_role(ctx, env, program, expected)` with a separately
reviewed uppercase SHA-256. It must check the receipt before each start.
No live approval follows from building a role.

### Selected workspace build and test

Only an externally reviewed Windows x64 scope for `empty` or `cache-only`
can admit this pair. Its exact bytes must match the ticket's approved
`scopeSha`. Cleanup ownership alone cannot authorize a helper. Supply the
following separate `privateHelper` object in that scope before review.
No setup, build or test command issues an approval or learns a pin from the
image it is about to execute.

| Required field | Reviewed value |
| --- | --- |
| `schema`, `role` | `1`, `workspace/build->workspace/test` |
| `slot`, `job`, `phase`, `ownerRootSha256` | Exactly the registered owner, ticket and phase |
| `image.file`, `image.target` | `wreckshop-private-files.exe`, `x86_64-pc-windows-gnullvm` |
| `image.sha256`, `image.inputsSha256` | Independent image pin and the exact sorted source fingerprint from `private_files.lua` |
| `image.manifestSha256`, `image.lockSha256` | Daybreak native Cargo manifest and lockfile |
| `image.compilerSha256`, `image.linkerSha256` | Selected rustc and rust-lld binaries |

Use uppercase SHA-256 throughout. The reviewed cleanup roots must own
`build/private-files.json`, the helper in `build/debug` and
`build/debug/deps`, and the complete `build/pipeline/private-files`
subtree without intersecting retention exclusions. Registration, capacity,
owner lock, step checks and the separate teardown review still apply.

The build step alone can issue the fixed offline, frozen Cargo invocation.
The native controller binds the successful build receipt and provenance
record to its finished step. Test checks both digests, then stages only
that slot's image beside the harness. It cannot compile the helper or
substitute a primary image. Warm builds recheck the prior publication and
retain the cold receipt and logs. A failed or interrupted build cannot
stand in for the last successful step. Missing approval or a changed
binding stops the affected consumer before it claims a step.

After a separate execution release, check
`build-validation-lifecycle/admission-recheck` and
`build-consumers/result-current` before an admitted cold and warm run.
Neither focused control substitutes for the isolated baseline.

### Layout metadata

For layout metadata use `local env, target = build.metadata_env(request, dir)`
and supply `target` as the sole `CARGO_TARGET_DIR` override to
`cargo.invoke`. The helper creates the approved Cargo home. Do not derive
either output from the primary checkout. A registered layout case reads
the actual workspace. Each of the seven discovery controls reads only its
own `src/Cargo.toml`. Output stays in the current case. The slot checks
the active step, arguments, paths and unchanged inputs on every read.
The focused regression is `build-target/cargo-arguments-unchanged`.
