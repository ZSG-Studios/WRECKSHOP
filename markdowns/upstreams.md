# Upstream source

Bevy, Rapier, Lightyear, Bevy Replicon, Bevy Steamworks and Wasmtime are squashed Git subtrees. The imported files and local patches are ordinary commits in WRECKSHOP. Each import records its exact upstream SHA in a `git-subtree-split` trailer.

The [upstream reader](../tools/pipeline/domains/build/upstream.lua) uses the current subtree prefixes. The reviewed Bevy split is `46d71dcabb9d3f95c3ad6531ca5c3f1d2af0a37a` and the Wasmtime split is `85de7f208d80ddbce37ae7457bd836ed88af250c`. The four [`upstream-check` subjects](#merge-a-reviewed-commit) passed on Windows x64 on 30 December 2026 and must run again after WS-253. The [WRECKSHOP consumer checks](#wreckshop-consumer-checks) remain pending.

## Review updates

Check [workspace route availability](skills/tooling.md#bootstrap-and-transition)
before using the comparison, Steam or Cargo examples below. They describe
the required behavior through migration. Keep any unavailable checks open.
Keep `xmake ws upstream` for comparing all six pinned revisions against
cached tracking refs and `xmake ws --fetch upstream bevy` for a separately
authorized fresh comparison. The reader resolves the original import and
branch. Confirm the configured remote before fetching.
A local patch does not change the imported revision. Only report a tip as
ahead of the import if Git verifies the ancestry.

Select `bevy`, `bevy-replicon`, `bevy-steamworks`, `lightyear`, `rapier` or
`wasmtime`. Fetching without a name refreshes all six remotes. Preserve
the worktree. Compare the reviewed revisions using their exact hashes.

```text
git log --oneline <pin>..<tip>
git diff --stat <pin> <tip>
```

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
   affected [WRECKSHOP consumer checks](#wreckshop-consumer-checks). A failed
   required check or unresolved patch conflict blocks the update. Use the
   recorded recovery revision if the update is withdrawn.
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

Each row records a local change on top of an import. Commits made before a folder move appear under the old path.

| Path | Commit | Reason | Remove when |
| --- | --- | --- | --- |
| `engine/bevy`: root manifest and the 21 crate manifests listed under `[patch.crates-io]`, except `bevy` itself | `a5c0ad98` | Label the crates `0.20.1+wreckshop` so plugin ranges such as `^0.20` accept the local source. A `0.20.0-dev` prerelease does not match. | The pin is an upstream release that satisfies every plugin range. |
| `engine/bevy`: `benches` and the `bevy_math`, `bevy_mesh`, `bevy_reflect` and `bevy_render` manifests | `a5c0ad98` | Keep `glam` 0.33, shared with Rapier, and the matching `hexasphere` 19. This reverses upstream change `098a4bfb`. | Rapier and the pinned Bevy use the same newer `glam`. |
| `engine/bevy/crates/bevy_render/src/lib.rs` | `54aec31e` | An opt-in render resource exposes the exact sent instant and ordinal for comparison with the client real clock. Render CPU boundaries cannot identify the selected sample. | Upstream exposes equivalent successful-send attribution or the supervised diagnostic is retired. |
| `engine/bevy/crates/bevy_winit/src` – `lib.rs` and `state.rs` | `c5ad710f` | Opt-in dispatch and return timestamps let the supervised client separate the prior update's tail from the interval to the next observed redraw callback that drove an update. | Upstream exposes equivalent callback and update timings or the supervised diagnostic is retired. |
| `engine/bevy/crates/bevy_dylib` | `786f69c5` | Link only the application layer through the Windows development DLL, since the full engine exceeds the PE export limit. | The full DLL links on Windows or `dev-dynamic-linking` is dropped. |
| `engine/bevy/crates/bevy_tasks/src`: `task_pool.rs`, `executor.rs`, `thread_executor.rs` | `ba872a9c`, `cf10db72`, `11172687` | Add `TaskPool::is_idle` and `TaskPool::thread_tasks`, so a finished session can prove that it left no task in Bevy's executors, neither in a pool nor tied to one thread. The executors are private, and only its own thread can read a local one. At each Bevy upgrade, search `bevy_tasks/src` for `.spawn(`, `spawn_many` and new executors, since a new way to start a task would not be counted. | Upstream reports whether a pool or a thread has unfinished tasks. |
| `engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs` | `f4968d20` | Order physics around Bevy's current transform propagation system. | The Rapier pin targets the pinned Bevy API. |
| `engine/bevy_replicon/src`: `server.rs`, `server/allow_disabling.rs`, `server/replication_query.rs`, `shared/message/server_event.rs` | `11c39280` | Adapt query access and event triggers to the pinned Bevy. Adds a conflict regression test for diagnosis. | The Replicon pin targets the pinned Bevy API and WRECKSHOP's replication path passes its conflict regression. |
| `engine/lightyear/crates`: seven files in frame interpolation, sync, deterministic replication, interpolation and prediction | `2ffe6b54` | Register system parameter access through the current Bevy API. | The Lightyear pin targets the pinned Bevy API. |
| `engine/lightyear/crates/connection/netcode/src/server.rs` and `server_plugin.rs` in the same directory | `668d0c1e` | WS-022. The time a consumer sees a disconnect cannot establish when the retiring peer was last active or when the server observed a timeout. Expose a read-only clock snapshot and typed timeout observations. | The pinned upstream exposes both times on the same clock, identifies resets and lost observations, and passes the WRECKSHOP rejoin regression through that API. |
| `engine/lightyear/crates/connection/netcode/src/server.rs` and `token.rs` in the same directory | `ba3ed5fd` | WS-253. Expiry was checked only on the connection request, and a pending handshake never ended, so a token could be admitted long after it expired. The challenge now carries the expiry, a late response is refused and the pending entry is removed. The link to which the server issued the challenge owns the admitted connection, so a copied request cannot redirect its timeout or disconnect. | The pinned upstream refuses a response after token expiry, ends pending entries and admits a response only from the link to which it issued the challenge. |
| `engine/lightyear/crates/connection/netcode/src/server.rs` and `server_plugin.rs` in the same directory | `ba3ed5fd` | WS-255. The host could not tell a client that left from one that vanished. The timeout observations now also record each disconnect packet that arrives on the link that owns its connection, for one update and at most 32 of them. The window is handed over after the packets are read, so a leave is visible in the update that ends its link. | The pinned upstream reports a received disconnect in the same update and keeps it apart from a timeout or a host disconnect. |
| `engine/lightyear/crates/connection/netcode/src/server.rs` and `token.rs` in the same directory | `ba3ed5fd` | WS-261. The Host accepted a client's challenge answer from any link that had sent a copy of its request, so a copied answer that arrived first took the connection. The Host's challenge now names the link it was sent to, and an answer from another link is ignored. The packet size and the client are unchanged. | The pinned upstream accepts an answer only from the link its challenge was sent to. |
| `engine/lightyear/crates/io/udp/src/endpoint.rs` | `b0daa9f1` | WS-254. The endpoint kept an entry for every remote address until that address sent again, so datagrams from many addresses grew memory without limit. A link that is closed or despawned now takes its entry with it. The number of links is limited in `game/server/sessions/unjoined.rs`. | The pinned upstream drops the address when its link goes away. |
| `engine/lightyear/crates/tests`: the manifest and six source files | `f08d2b23` | Make Avian and Leafwing optional so the integration tests build without them. `avian2d` 0.8.0 and `leafwing-input-manager` 0.22.0 do not compile against the pinned Bevy. `lightyear_benches` and `lightyear_benches_divan` turn the default features off, so they now build without physics and their numbers cannot be compared with upstream's. This corrects the commit message's "upstream behaviour is unchanged". | Releases of both compile against the pinned Bevy. |
| `engine/bevy_steamworks/Cargo.toml` | `66932cb2` | Use the local Bevy 0.20 crates instead of 0.19. | An upstream release supports the pinned Bevy. The path redirect may still be needed. |
| `engine/wasmtime`: two `.gitmodules` files and three conformance suite references under `tests/` | `2eed6686` | Omit external test data the worker does not build. | A scoped diagnostic needs the omitted data and its approved inputs are available. |
| `engine/bevy/.gitattributes`: the `* text=auto` line | `8f9cb0e8` | It overrides the root `* -text`, so `core.autocrlf=true` changed Bevy bytes on checkout. | The root rule outranks nested attribute files, which Git does not offer. Until then, drop the line again after every Bevy update. |
| `engine/bevy/examples/mobile/android/.gitattributes`: the `*.bat text eol=crlf` line | `8f9cb0e8` | It checked out `gradlew.bat` with other bytes than its blob. | As above. Drop it again after every Bevy update. |

**Line endings after an update.** A merge can restore conversion rules in any subtree. The `line-endings-fixed` discovery control names each file a clone could change. Remove the rule that does it, in a commit of its own.

**Add or change a patch.** Commit it separately from other work and update its
row in the same commit. Name the upstream issue or fix when one exists. A
difference with no row fails N0. A row with no difference is removed.
Verify the patch through the affected WRECKSHOP consumer and record the
regression it covers. Keep any targeted upstream diagnostic evidence separate.

**Tests inside a patch.** They are upstream diagnostics and belong to no
registered suite, under [dependency validation](plan/delivery.md#dependency-validation).
This covers `passive_timing_tests`, `passive_clock_tests` and the four WS-253
handshake tests and two WS-255 leave tests in Lightyear's netcode crate, the two
WS-254 address tests in its
UDP crate and `writer_without_priority_still_conflicts` in Bevy Replicon.
The registered `server::authority::peer_timing` cases check how the game uses
the Lightyear values. They do not repeat the patch's own tests, and no
registered case covers the Replicon conflict check. Review these tests when an
update changes the patched files.

**List the actual changes.** Compare each subtree with its imported tree. Use a
full clone. These commits are the current imports.

```text
git diff --stat cb44f284: HEAD:engine/bevy
git diff --stat 921f7f91: HEAD:engine/rapier
git diff --stat 63da1b7a: HEAD:engine/lightyear
git diff --stat 42316d69: HEAD:engine/bevy_replicon
git diff --stat 4b14a3c4: HEAD:engine/bevy_steamworks
git diff --stat 450f3f6d: HEAD:engine/wasmtime
```

After an update, replace that line's commit with the new squash commit, whose
message carries the new `git-subtree-split`. N0 records this output with a
digest of each full diff.

## WRECKSHOP consumer checks

Follow [dependency validation](plan/delivery.md#dependency-validation) for each
affected capability. Use WRECKSHOP's real feature set, configuration and entry
point. Verify the observable result independently and retain a control that
fails for the expected reason. Record the revision, role, target and evidence
layer. Keep unavailable SDK, editor and live paths pending.

| Pin | WRECKSHOP path and observation |
| --- | --- |
| Bevy | Use WRECKSHOP client and headless server startup and update paths. Observe the affected systems, transforms or task shutdown. Exercise rendering in the graphical client or editor viewport when affected, and verify the Windows development DLL through the actual dynamic client when that feature changes. |
| Rapier | Step WRECKSHOP's 2D and 3D physics contexts as applicable. Observe the affected transform sync, contacts, joints or character movement in the authoritative world. For SDK operations, issue them through a guest and independently sample that world. |
| Lightyear | Use WRECKSHOP's client and server registrations and headless updates for initialization. Use connected clients in LIVE-01 for transport, prediction, interpolation and correction. |
| Bevy Replicon | Exercise WRECKSHOP's replication registration and connected client and server path. Verify server-selected entities and fields at the client and cover affected query or event conflicts. |
| Bevy Steamworks | Use the optional WRECKSHOP client and check local startup with Steam absent. Verify Steam initialization and callbacks in the configured client, and the redistributable in exported artifacts. Check the default build remains Steam-free. |
| Wasmtime | Use the WRECKSHOP worker and its wire and ABI checks. Run a real guest through the public SDK and host when available. Verify the result, rejection and recovery through the affected worker, gameplay or authoring path. |

For an editor change, exercise the actual editor action or Wasm authoring
extension. Check the document or preview, then reopen persisted changes or
verify exported effects in the stock game as applicable. For a gameplay addon,
compare the guest verdict with an independent observation of the actual world
or service. A rejected operation must leave prior state intact.

## Diagnosing integration failures

Follow [dependency validation](plan/delivery.md#dependency-validation).
Reproduce the failing WRECKSHOP behavior first. If our configuration and
adapter checks cannot explain it, isolate only the relevant library operation.
Record the exact pins, resolved features, local patches and toolchain.
A standalone manifest may select a different Bevy version. Compare the
resolved graph with the product before drawing conclusions. Preserve the
failure and rerun the original WRECKSHOP path after the fix.

## Steamworks compatibility

[Bevy Steamworks](../engine/bevy_steamworks/) 0.17.0 at `649838f9fec757703a817b08d6fdfd66ad88cb3c`
uses the local Bevy 0.20 app and ECS crates in this checkout. Preserve the
upstream licenses and review this patch on every update. The default build
does not require Steam. Keep the optional client checks separate.

```text
xmake ws --steam build
xmake ws --steam test
xmake ws --steam catalog movement-rust
```

Run the development client through `xmake ws --steam run` with a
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

The first Wasmtime update connected the new prefix to the original import `fc498a2a` at split `2984ebe33cde25d67ea118063785fd101690c13b`. The metadata merge `74febe6a` retained the exact local tree, including the excluded test references.

Start from clean local `main` at the recorded recovery revision. Use
`git subtree merge --squash --prefix=<reviewed-path> <reviewed-tip>` with
the exact commit just reviewed. Resolve merge conflicts in that subtree
before updating the lockfile. Dependencies owns the lock refresh and notices.
Review `git diff -- Cargo.lock` and the resolved graph before verification.
Keep the reviewed lock fixed across the following Windows checks.

[The game entry point](../game/main.rs) requires exactly one role. A workspace
check with every feature would enable both client and server. Check the
maximal supported feature sets separately, including all targets for each role.
Run the checks below only under MAIN's reviewed release.

The four `upstream-check` subjects passed on Windows x64 on 30 December 2026.
Each receipt records commit `6cef4912`, a digest of the uncommitted changes at
the time, a zero Cargo exit code and `Cargo.lock` SHA-256 `15A050C6B206FDF9BBC123D27361EF28F9182F551FDDFCCF29CE20FBF026FC2A`.
A different lockfile, engine tree or game source needs a fresh result. The WS-253
repair of 31 December changed all three, so all four subjects must run again.

| Subject | Run | `result.json` SHA-256 |
| --- | --- | --- |
| `workspace` | `2026-12-30_17-52-12` | `97A4FD387A83EB46469EE710FE73898765EF848CAEBF60CD897EB9A71405E626` |
| `client` | `2026-12-30_18-01-24` | `E94D39267B717196B13E1E1BB01666BC3D1CFFCBA14EC0E78740C4D0C1ED7B71` |
| `server` | `2026-12-30_18-15-21` | `839E61B9363AF9CB4020BAC081A338B356F44001E5F3EFC1313273E1C6B689A9` |
| `dev` | `2026-12-30_18-21-48` | `460A75AED2FC40F6E0BAB1181C5B8ECE10F49D078228AAFCD7999FF4BE8CC8E0` |

The first three are compile checks. `dev` also ran the game tests. None proves
consumer behavior or loads the development DLL through the Windows client.
Keep those checks open.

| Command | Required evidence |
| --- | --- |
| `xmake ws --offline upstream-check workspace` | Locked workspace check with default features. |
| `xmake ws --offline test` | Locked default workspace tests with the registered case inventory. |
| `xmake ws --offline upstream-check client` | Locked maximal client check with `--all-targets` and no server feature. |
| `xmake ws --offline upstream-check server` | Locked maximal server check with `--all-targets`, default features disabled and no client features. |
| `xmake ws --offline upstream-check dev` | Locked game tests with `dev-remote,dev-dynamic-linking` enabled together on the client. Verify the development DLL separately through the actual Windows client and record the loaded module path and digest alongside the client image and build receipt. |
| `xmake ws --offline build-client` | Ordinary client build and published image receipt. |
| `xmake ws --offline build-server` | Headless server build and matching adjacent worker receipt. |

Independently run the affected [WRECKSHOP consumer checks](#wreckshop-consumer-checks)
and the [server dependency graph check](plan/runtime.md#before-the-first-session).
Keep the required artifact, optional Steam and release checks separate.
Record the actual revision, features, target, command outcome and original
receipts for each check. A build alone cannot establish runtime behavior.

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

Use the same pinned Cargo environment to inspect the dependency tree
for the same lock used by the paired development check above. Keep admission and
output checks in force. The [Cargo adapter](../tools/pipeline/domains/build/cargo.lua)
defines the workspace environment.

```text
cargo tree --locked --workspace
```
