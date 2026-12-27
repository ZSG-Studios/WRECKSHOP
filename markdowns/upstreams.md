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

Review and commit any necessary adjustments with the lockfile. Keep local changes to each upstream in a separate commit so they are easy to revisit.

## Current integration

- The [root manifest](../Cargo.toml) redirects plugin dependencies to the local Bevy crates. Upstream Bevy main reports `0.20.0-dev`. The plugin-facing package versions use `0.20.1+wreckshop` to satisfy stable `0.20` ranges. The Git pin identifies the actual source.
- The Bevy manifests reverse upstream change `098a4bfb` to share the `glam` 0.33 vector types with Rapier. Rapier follows Bevy's current transform propagation order. Lightyear and Replicon use the updated Bevy query, system access and event APIs.
- Lightyear uses Replicon to synchronize server-selected Bevy entities and components. Lightyear handles transport, prediction and interpolation. The host registers the plugins without starting a network session.
- Free-flight, pan and pan-orbit camera support, Bevy settings and Solari are compiled into the standard host. Solari needs compatible hardware and explicit runtime setup. `dev-remote` and `dev-dynamic-linking` are optional host features. Enabling the Remote API alone does not start an inspection server.
- On Windows the full Bevy DLL exceeds the PE export limit. The optional `dev-dynamic-linking` feature links `bevy_app` and its dependencies through `bevy_dylib`, with the remaining modules in the executable. Other desktop targets retain Bevy's original dynamic linking behavior. Use Cargo to run dynamic builds so it can locate the DLLs.
- Wasmtime's three external conformance suites and two submodule descriptors are excluded. The worker builds from the runtime sources. Running those upstream conformance suites separately requires their original test data.
- Git preserves Bevy's example asset link and Wasmtime's tooling link. Windows checkouts without symlink support store the target paths in those files. Neither link is required by the game build.

To inspect the dependency tree or check both development features, run these from the repository root.

```powershell
.\tools\cargo.ps1 tree --locked --workspace
.\tools\cargo.ps1 test --locked -p wreckshop --features 'dev-remote,dev-dynamic-linking'
```
