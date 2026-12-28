# Upstream source

Bevy, Rapier, Lightyear, Bevy Replicon, Bevy Steamworks and Wasmtime are squashed Git subtrees. The imported files and local patches are ordinary commits in WRECKSHOP. Each import records its exact upstream SHA in a `git-subtree-split` trailer.

Wasmtime now lives at `engine/wasmtime`. Until that path has a subtree record, `tools/upstream.ps1` reads the pin from the original `libraries/wasmtime` history. Git's `subtree merge --squash` looks up the current prefix independently.

## Review updates

Use `.\tools\xmake.ps1 upstream` to compare all six pins with cached
tracking refs. Use `.\tools\xmake.ps1 --fetch upstream bevy` for a fresh
Bevy comparison. These checks leave local changes in place. A local patch
does not change the imported revision. A different tip is only reported
as ahead of the import if Git can verify the ancestry.

List the pins, then fetch the branch you want to review. Fetching restores the upstream remote on a fresh clone and leaves the working tree alone.

```powershell
.\tools\upstream.ps1 | Format-List
$source = .\tools\upstream.ps1 bevy -Fetch
git log --oneline "$($source.Pin)..$($source.Tip)"
git diff --stat $source.Pin $source.Tip
```

Use `bevy`, `bevy-replicon`, `bevy-steamworks`, `lightyear`, `rapier` or `wasmtime`. Omit the project name with `-Fetch` to refresh all six remotes.

## Update policy

Engine reviews upstream changes about every quarter ([D-09](plan/decisions.md))
and records whether to update or keep each pin. Update only for one of these
reasons. A newer tip alone is not enough.

- A security advisory affects code WRECKSHOP ships or uses to build.
- A named check needs an upstream fix or feature.
- A supported target or a selected library requires a newer version.

Launch may ship the pinned Bevy revision even if it is a development snapshot.
The `0.20.1+wreckshop` version label satisfies plugin ranges. It does not make
the pin an upstream release.

1. **Propose.** Engine records the reason, target commit, affected
   [local patches](#local-patches) and recovery revision. MAIN approves the
   scope. Update one upstream at a time. Move Bevy and the adaptations its
   plugins need as one reviewed set.
2. **Verify.** Follow the [merge steps](#merge-a-reviewed-commit) and run the
   [focused suites](#focused-upstream-suites). A failed suite or an unexplained
   patch conflict stops the update. Return to the recovery revision.
3. **Freeze.** Fix all six pins and `Cargo.lock` for each release candidate
   before N4 and launch. A later change creates a new candidate and invalidates every
   affected result.

**Advisories.** Before every candidate and again at REL-01, Engine checks the
published advisories for the six upstreams, every `Cargo.lock` package, and the
native libraries, toolchains and guest runtimes in use. Record the date,
sources, advisory, affected version, whether shipped code reaches it, and the
outcome. An unreviewed or unresolved applicable advisory blocks the candidate.
Daybreak owns the method, the severity decision and any exception.

Ship a critical security fix within 24 to 48 hours of confirming a real
security issue, and other security fixes within seven days ([D-08](plan/decisions.md)). Support only the latest version.
Keep its pins, lockfile and patches so it can be rebuilt and fixed. Urgency shortens no check on the affected code. Follow
[Security updates](plan/packages.md#security-updates) for shipping a fix and
for rollback limits.

## Local patches

Each row is a local change on top of an import, checked against Git on
27 December 2026. Commits made before a folder move appear under the old path.

| Path | Commit | Reason | Remove when |
| --- | --- | --- | --- |
| `engine/bevy`: root manifest and the 21 crate manifests listed under `[patch.crates-io]`, except `bevy` itself | `a5c0ad98` | Label the crates `0.20.1+wreckshop` so plugin ranges such as `^0.20` accept the local source. A `0.20.0-dev` prerelease does not match. | The pin is an upstream release that satisfies every plugin range. |
| `engine/bevy`: `benches` and the `bevy_math`, `bevy_mesh`, `bevy_reflect` and `bevy_render` manifests | `a5c0ad98` | Keep `glam` 0.33, shared with Rapier, and the matching `hexasphere` 19. This reverses upstream change `098a4bfb`. | Rapier and the pinned Bevy use the same newer `glam`. |
| `engine/bevy/crates/bevy_dylib` | `786f69c5` | Link only the application layer through the Windows development DLL, since the full engine exceeds the PE export limit. | The full DLL links on Windows or `dev-dynamic-linking` is dropped. |
| `engine/bevy/crates/bevy_tasks/src`: `task_pool.rs`, `executor.rs`, `thread_executor.rs` | `ba872a9c`, `cf10db72`, `11172687` | Add `TaskPool::is_idle` and `TaskPool::thread_tasks`, so a finished session can prove that it left no task in Bevy's executors, neither in a pool nor tied to one thread. The executors are private, and only its own thread can read a local one. At each Bevy upgrade, search `bevy_tasks/src` for `.spawn(`, `spawn_many` and new executors, since a new way to start a task would not be counted. | Upstream reports whether a pool or a thread has unfinished tasks. |
| `engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs` | `f4968d20` | Order physics around Bevy's current transform propagation system. | The Rapier pin targets the pinned Bevy API. |
| `engine/bevy_replicon/src`: `server.rs`, `server/allow_disabling.rs`, `server/replication_query.rs`, `shared/message/server_event.rs` | `11c39280` | Adapt query access and event triggers to the pinned Bevy. Adds a conflict regression test. | The Replicon pin targets the pinned Bevy API and still passes that test. |
| `engine/lightyear/crates`: seven files in frame interpolation, sync, deterministic replication, interpolation and prediction | `2ffe6b54` | Register system parameter access through the current Bevy API. | The Lightyear pin targets the pinned Bevy API. |
| `engine/lightyear/crates/tests`: the manifest and six source files | `f08d2b23` | Make Avian and Leafwing optional so the integration tests build without them. `avian2d` 0.8.0 and `leafwing-input-manager` 0.22.0 do not compile against the pinned Bevy. `lightyear_benches` and `lightyear_benches_divan` turn the default features off, so they now build without physics and their numbers cannot be compared with upstream's. This corrects the commit message's "upstream behaviour is unchanged". | Releases of both compile against the pinned Bevy. |
| `engine/bevy_steamworks/Cargo.toml` | `66932cb2` | Use the local Bevy 0.20 crates instead of 0.19. | An upstream release supports the pinned Bevy. The path redirect may still be needed. |
| `engine/wasmtime`: two `.gitmodules` files and three conformance suite references under `tests/` | `2eed6686` | Omit external test data the worker does not build. | The suites are vendored or fetched for the focused runner. |
| `engine/bevy/.gitattributes`: the `* text=auto` line | `8f9cb0e8` | It overrides the root `* -text`, so `core.autocrlf=true` changed Bevy bytes on checkout. | The root rule outranks nested attribute files, which Git does not offer. Until then, drop the line again after every Bevy update. |
| `engine/bevy/examples/mobile/android/.gitattributes`: the `*.bat text eol=crlf` line | `8f9cb0e8` | It checked out `gradlew.bat` with other bytes than its blob. | As above. Drop it again after every Bevy update. |

**Line endings after an update.** A merge can restore conversion rules in any subtree. The `line-endings-fixed` discovery control names each file a clone could change. Remove the rule that does it, in a commit of its own.

**Add or change a patch.** Commit it separately from other work and update its
row in the same commit. Name the upstream issue or fix when one exists. A
difference with no row fails N0. A row with no difference is removed.

**List the actual changes.** Compare each subtree with its imported tree. Use a
full clone. These commits are the current imports.

```powershell
git diff --stat b65a52c2: HEAD:engine/bevy
git diff --stat 921f7f91: HEAD:engine/rapier
git diff --stat 63da1b7a: HEAD:engine/lightyear
git diff --stat 42316d69: HEAD:engine/bevy_replicon
git diff --stat 4b14a3c4: HEAD:engine/bevy_steamworks
git diff --stat fc498a2a: HEAD:engine/wasmtime
```

After an update, replace that line's commit with the new squash commit, whose
message carries the new `git-subtree-split`. N0 records this output with a
digest of each full diff.

## Focused upstream suites

The engines are excluded from the root workspace, so workspace tests never run
their own suites. These runners are planned. Engine builds and runs them and
Testing & Validation reviews the results.

| Subject | Cover at least |
| --- | --- |
| `engine/bevy/patched` | Tests for `bevy_math`, `bevy_mesh`, `bevy_reflect`, `bevy_ecs`, `bevy_tasks` and `bevy_transform`, a `bevy_render` build, and a Windows start with `dev-dynamic-linking`. Turn on `multi_threaded` for `bevy_ecs`, `bevy_tasks` and `bevy_transform`, as the game does. Without it they compile Bevy's single-threaded task pool instead of the patched `task_pool.rs`. |
| `engine/rapier/2d`, `engine/rapier/3d` | The tests of each Bevy binding, including transform sync, joints and the character controller |
| `engine/bevy_replicon/core` | The full crate suite, including the added query conflict test |
| `engine/lightyear/patched` | [Commands A and B](#lightyear-commands), which include the five patched crates and `lightyear_tests` |
| `engine/bevy_steamworks/build` | A build with the `steam` feature and local start with Steam absent. A live session is separate evidence. |
| `engine/wasmtime/worker` | Runtime tests that need no omitted data, plus the worker's own checks. List the omitted conformance suites as not run. |

- **Test the shipped graph.** A subtree run on its own manifest can resolve
  registry Bevy. Apply the root redirects and compare the resolved packages
  with the host graph first. Stop if they differ. Keep lockfiles and build
  output under `.data/` and leave the vendored tree unchanged.
- **Count the cases.** Record expected, run, skipped and failed tests. Compare
  against the unpatched upstream only where it can build. Zero tests, a new
  unexplained failure or an unlisted skip fails the run.
- **When.** Record the first baseline for N0. Repeat the affected
  suites after every pin, patch, redirect or feature change and on the final
  pins. The [whole Bevy run](organization.md#native-bevy-core) stays separate.

### Lightyear commands

Avian and Leafwing do not compile against the pinned Bevy, so these commands
leave their tests out. **A pass here is not a full Lightyear pass.**

`$redirects` is a Cargo config that points the root `[patch.crates-io]` entries
at the worktree's `engine/`. Keep `--test-threads=1`: the tests share a mock
clock, and Cargo does not read
[Lightyear's own setting](../engine/lightyear/.cargo/config.toml) from the root.

Command A needs no patch. Compile it first, with the same packages and
features. `--keep-going` shows every crate that fails to compile, not only the
first. Run A only if this step passes. It does not compile doctests.

```powershell
cargo build --tests --keep-going --offline --config $redirects --manifest-path engine\lightyear\Cargo.toml `
  -p lightyear -p lightyear_crossbeam -p lightyear_link -p lightyear_udp -p lightyear_websocket `
  -p lightyear_webtransport -p lightyear_connection -p lightyear_p2p -p lightyear_raw_connection -p lightyear_netcode `
  -p lightyear_core -p lightyear_sync -p lightyear_utils -p lightyear_frame_interpolation -p lightyear_inputs `
  -p lightyear_inputs_native -p lightyear_inputs_bei -p lightyear_deterministic_replication -p lightyear_replication -p lightyear_prediction `
  -p lightyear_interpolation -p lightyear_serde -p lightyear_transport -p lightyear_messages -p lightyear_tools `
  --features "lightyear/udp,lightyear/netcode,lightyear_udp/server,lightyear_udp/p2p,lightyear_udp/lobby,lightyear_transport/compression_lz4,lightyear_deterministic_replication/p2p,lightyear_inputs_bei/client,lightyear_websocket/server,lightyear_webtransport/server,lightyear_webtransport/client,lightyear_tools/cli,lightyear_inputs/prediction"
```

Then run A. Expect 636 tests, 29 doctests run and 47 ignored.

```powershell
cargo test --offline --no-fail-fast --config $redirects --manifest-path engine\lightyear\Cargo.toml `
  -p lightyear -p lightyear_crossbeam -p lightyear_link -p lightyear_udp -p lightyear_websocket `
  -p lightyear_webtransport -p lightyear_connection -p lightyear_p2p -p lightyear_raw_connection -p lightyear_netcode `
  -p lightyear_core -p lightyear_sync -p lightyear_utils -p lightyear_frame_interpolation -p lightyear_inputs `
  -p lightyear_inputs_native -p lightyear_inputs_bei -p lightyear_deterministic_replication -p lightyear_replication -p lightyear_prediction `
  -p lightyear_interpolation -p lightyear_serde -p lightyear_transport -p lightyear_messages -p lightyear_tools `
  --features "lightyear/udp,lightyear/netcode,lightyear_udp/server,lightyear_udp/p2p,lightyear_udp/lobby,lightyear_transport/compression_lz4,lightyear_deterministic_replication/p2p,lightyear_inputs_bei/client,lightyear_websocket/server,lightyear_webtransport/server,lightyear_webtransport/client,lightyear_tools/cli,lightyear_inputs/prediction" `
  -- --test-threads=1
```

`lightyear_inputs/prediction` is needed because a test in `lightyear_inputs`
uses code behind it, and only `lightyear`'s input features would turn it on.
Naming it also adds `lightyear_inputs` to `lightyear`, which turns on its
`interpolation` feature. Both are what an input feature of `lightyear` gives.
The first run of A lacked the feature: `lightyear_inputs` did not compile and
none of the tests ran. The command was at fault, not the source.

**A does not test the game's own feature set.** The game takes `lightyear` with
its defaults, `netcode` and `udp`, and pulls in no input crate. A selects 25
packages at once and resolves a larger, unified set. Check the game's set through
the game's own build and tests.

Command B needs the [test crate patch](#local-patches). Expect 204 tests run and
5 ignored.

```powershell
cargo test --offline --no-fail-fast --config $redirects --manifest-path engine\lightyear\Cargo.toml -p lightyear_tests --no-default-features --features std,test_utils,p2p,p2p_websocket,p2p_webtransport,webtransport -- --test-threads=1
```

The five patched crates alone, without `--features`, run 161 tests. Add
`--features lightyear_deterministic_replication/p2p` to run all 164: it turns on
`remote_checksum_waits_for_the_local_checksum`,
`local_checksum_waits_for_each_remote_peer` and
`p2p_session_lifecycle_updates_input_rollback_floor`. Command A includes it.

These tests stay out:

| Left out | Tests | Reason |
| --- | --- | --- |
| `lightyear_tests`: [`client_server::avian`](../engine/lightyear/crates/tests/src/client_server/avian) (8) and [`client_server::deterministic`](../engine/lightyear/crates/tests/src/client_server/deterministic) (7) | 15 | Built on Avian |
| `lightyear_tests`: `client_server::input::leafwing` (12) and `host_server::input::leafwing` (2) | 14 | Test Leafwing |
| `client_server::prediction::correction::post_rollback_correction_smooths_velocities` | 1 | Uses Avian types |
| `multi_server::steam::test_steam_server_with_netcode_server` | 1 | Steam transport is disabled. Also ignored upstream |
| `lightyear_avian2d` (40), `lightyear_avian3d` (38), `lightyear_inputs_leafwing` (15 and 1 doctest) | 93 | The adapters themselves |
| Examples `projectiles` (1) and `spaceships` (9) | 10 | Built on Avian and Leafwing |
| `test_client_owned_entity_rebroadcasts_updates_to_other_clients` | 1 ignored | Ignored upstream |
| `dhat_warmed_idle_network_frame`, `dhat_warmed_bidirectional_messages`, `dhat_warmed_replication_update`, `dhat_warmed_prediction_update` | 4 ignored | Manual heap profiles |
| `test_since_last_ack`, `test_acks_multi_packet`, `test_replicate_new_connection` | 3 | Their module, `replication_advanced`, is commented out upstream |

The Leafwing tests include the only end-to-end cases showing that a server
refuses input for an entity the sender does not control. WRECKSHOP needs its own
check for that.

For the graph comparison above, use `cargo tree` with the same packages and
features. Metadata for the whole workspace also lists crates these commands
never build.

## Steamworks compatibility

[Bevy Steamworks](../engine/bevy_steamworks/) 0.17.0 at `649838f9fec757703a817b08d6fdfd66ad88cb3c`
uses the local Bevy 0.20 app and ECS crates in this checkout. Preserve the
upstream licenses and review this patch on every update. The default build
does not require Steam. Use the portable Windows launcher for the optional client.

```powershell
.\tools\xmake.ps1 --steam build
.\tools\xmake.ps1 --steam test
.\tools\xmake.ps1 --steam catalog movement-rust
```

Run the development client through `.\tools\xmake.ps1 --steam run` with a
configured Steam application. Cargo supplies the native library search path.
An exported build still needs the matching redistributable and packaging review.
Keep Steam files out of builds without the feature. A missing or incompatible
Steam library must be named in the error.
The catalog returns before Steam initialization. In the graphical client the
plugin starts before rendering and owns callbacks. If initialization fails,
local mode remains available. No test App ID or account is embedded.

Lightyear Steam transport stays disabled. If enabled later, share the initialized
client with its sockets resource and keep a single callback owner. Test a live
session, overlay and Workshop operations separately from compile checks.

## Merge a reviewed commit

**First Wasmtime update.** Before merging, use `git log --format=full --grep='^git-subtree-dir: engine/wasmtime/*$'` to check the current prefix. If its history is missing, establish and review a subtree record for `engine/wasmtime` tied to the original import before applying any upstream changes. Verify the original split against `libraries/wasmtime` history and compare the vendored tree before and after recording the new prefix to confirm it retains all local patches. Record the pre-update revision as the recovery point, then review the target revision and resulting lockfile.

Start from a clean working tree on a branch of your choice. The command uses the exact commit just reviewed. Git performs a three-way merge with the local patches. Resolve any conflicts in that subtree before updating the lockfile.

```powershell
git subtree merge --squash --prefix=$($source.Path) $source.Tip
.\tools\cargo.ps1 check --workspace
.\tools\cargo.ps1 test --locked --workspace
.\tools\cargo.ps1 check --locked --workspace --all-features
git diff -- Cargo.lock
```

These commands cover WRECKSHOP's workspace only. A combined build also merges
the client and server features. Run the [focused suites](#focused-upstream-suites)
for the upstream and its dependents, then the separate
[role builds](plan/runtime.md#before-the-first-session) and server graph check.

Before accepting the update, review the incoming changes against each local
patch, registration, template, caller and pin. Reject any return of retired
behavior. Keep licenses and notices current, and record public API differences
with migration guidance for affected code.

Review and commit any necessary adjustments with the lockfile. Keep local changes to each upstream in a separate commit so they are easy to revisit. Update [Local patches](#local-patches) to match.

## Current integration

See [Local patches](#local-patches) for every change to upstream source.

- The [root manifest](../Cargo.toml) redirects plugin dependencies to the local Bevy crates. Upstream Bevy main reports `0.20.0-dev`. The plugin-facing package versions use `0.20.1+wreckshop` to satisfy stable `0.20` ranges. The Git pin identifies the actual source. Only the crates listed there are redirected. Adding a plugin that uses another Bevy crate needs the [version and redirect steps](plan/bindings.md#version-and-dependency-check).
- Lightyear uses Replicon to synchronize server-selected Bevy entities and components. Lightyear handles transport, prediction and interpolation. The host registers the plugins without starting a network session.
- Free-flight, pan and pan-orbit camera support, Bevy settings and Solari are compiled into the standard host. Solari needs compatible hardware and explicit runtime setup. `dev-remote` and `dev-dynamic-linking` are optional host features. Enabling the Remote API alone does not start an inspection server.
- On Windows the optional `dev-dynamic-linking` feature links `bevy_app` and its dependencies through `bevy_dylib`, with the remaining modules in the executable. Other desktop targets retain Bevy's original dynamic linking behavior. Use Cargo to run dynamic builds so it can locate the DLLs.
- Git preserves Bevy's example asset link and Wasmtime's tooling link. Windows checkouts without symlink support store the target paths in those files. Neither link is required by the game build.

To inspect the dependency tree or check both development features, run these from the repository root.

```powershell
.\tools\cargo.ps1 tree --locked --workspace
.\tools\cargo.ps1 test --locked -p wreckshop --features 'dev-remote,dev-dynamic-linking'
```
