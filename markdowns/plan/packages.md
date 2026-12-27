# Packages, distribution and world operations

[Plan](README.md) · [Creator tools](editor.md) · [Runtime](runtime.md) · [Acceptance](acceptance.md)

This design adapts the player and creator workflows in EGP Master §§3–5, 7, 10–11, 16, 22–23 and Technical §§4–6. The [existing catalog](../../game/runtime/addon-host/mod.rs) only reads embedded movement definitions. WRECKSHOP still needs the release format, resolver, installed library, updater and services below. Trial details such as retention counts and service providers independently.

## One package model

Keep the editable [realm layout](../design.md#package-layout). Produce an immutable release manifest from those inputs. Give a playable experience one root and start scene. A mode supplies rules and compatible provider slots under that root. An addon supplies independently selectable behavior, services or content. A collection describes a portable profile. A trusted editor extension has its own local installation path outside that model.

Apply the [Wasm gameplay boundary](core.md#wasm-gameplay-boundary) to every executable experience, mode and addon, including Sandbox and all other first-party projects. Only the native Rust platform loader integrates gameplay with Bevy and its libraries. Editor play, clients and servers run package logic as Wasm guests through the same versioned public C ABI. Packages cannot register native gameplay plugins.

Declare either a standalone Wasm module or a Wasm runtime paired with its managed or script payload for each executable entry. A package containing only data, assets or WESL needs no gameplay entry. Keep WESL in the rendering path. A package combining effects and gameplay declares each separately.

**Independent modes.** A mode author packages and versions the mode separately from its host experience. Declare required contracts, provider slots and client and server profiles identifying each applicable guest entry. Validate the package and each realm through the same guest loader and public ABI as addons. Install the unchanged race mode in Sandbox and the vehicle course. Verify each realm starts only its selected entry under the existing experience root. A missing required entry or incompatible contract must leave the active selection intact.

Reuse player identity and compatible packages across experiences. Keep saves, characters, inventories and grants scoped to their own game. Switch games with the same player and mode, then return and verify each game retains its own state.

- Identify publisher, stable package ID, kind, immutable release version, host and schema ranges, dependencies, public contracts, supported games, permission requests, resource limits, settings, migration range, license and notices. Keep provider metadata such as a Workshop item ID separate. Reject different bytes claiming the same release artifact.
- Enumerate files, side, target, size, exact digest and signature evidence. Separate client and server payloads, immutable shared runtime and private script or managed payload. Declare full asset and WESL source dependencies. Permit code-free content. Keep gameplay source and debugging symbols optional. Local authoring must work without a public listing.
- Derive public contracts from real uses such as picking, placing, connecting bodies and displaying a prompt. Map each to a native Bevy feature and document units, data, result and refusal cases. Add player, damage and screen operations as experiences require them. Keep the old EGP namespace examples as references only. A compatible schema without a running provider cannot deliver a sensor event.
- Let authors publish a framework, mode, map, prefab, model, material, animation, sound, UI or service independently. An alarm's optional sensor integration may remain dormant while manual activation works. A game-specific browser must explain which contract another game lacks.

**Sandbox follows the same path.** Its manifest selects ordinary addons. The platform must start without that manifest. Installing or disabling Sandbox changes the selected experience and its dependency set. It grants no private API or automatic server privileges. Verify an independent creator can build a different game with the same [core tools](core.md#where-a-feature-belongs).

### Resolution and permissions

1. Select game, mode, owner profile and policy. Verify publisher continuity, entitlement and exact release identity independently of its source. Use the same validation for a local file, direct host, registry or Workshop download.
2. Resolve one version per publisher and package per world. Replay exact locks for join, restore and import. For new solves use a versioned candidate index, stable releases by default and the newest jointly compatible versions. Respect holds and keep unrelated locked choices. Prefer the largest compatible set of requested updates and break ties by stable ID and version. Reordering folders, downloads or jobs must yield the same graph or the same blocking chain.
3. Resolve required dependencies first and reject cycles. Optional parts activate only when independently satisfied or explicitly selected. Report the missing field, version or provider and the smallest remedy. An incomplete solve leaves the current set intact.
4. Use the versioned open baseline for an omitted mod policy. Allow a game to restrict or close access. An empty export list contributes no game contracts. Apply platform limits, provider exports, game and mode permissions, server rules, owner restrictions and addon requests together. Denial wins. Recheck current player rights at use and completion. Privileges never expand because an update requests them.
5. Respect the owner's load order after dependencies. For each replacement slot the last eligible provider wins. Inactive contenders register no handlers for that slot. Other compatible features may run. Show all contenders, the winner and who controls order. Show a separate **Unsupported override** notice when a technically permitted replacement differs from developer preferences. An endorsement cannot clear a mandatory denial.
6. Resolve numeric modifiers in canonical order, applying additions, then scales, then clamps. Reject conflicting bounds. Reserve guards and transaction handling for legitimate authorities. Validate a complete candidate before activation.

| Record | Includes | Scope |
| --- | --- | --- |
| Shared session contract | Experience, mode, protocol, schemas, gameplay settings, collision data, active shared parts, ordered providers and policy revision | All peers agree on the same public identity. |
| Authority lock | Shared contract plus exact server modules, private dependencies and configuration references | The server and authorized recovery owner retain it. |
| Required client lock | Required client code, assets, WESL, rights and target variants | Each client verifies its own approved bytes. Native platform assets may differ. Keep the same guest contracts and package identities on desktop and mobile. |
| Local overlay | Permitted local providers, settings and temporarily suspended choices | Restore the player's committed profile after leave, cancellation, failure or crash. |

Keep packages, provider order and maximum capabilities fixed through the session. Apply role changes, consent withdrawal, bans and mandatory blocks immediately. Stop affected pending work safely. Close admission if a required service or guard becomes invalid. Never replace a withdrawn release live.

## Profiles and storage

| Action | Result |
| --- | --- |
| Enable | Automatically obtain and enable required direct and transitive dependencies in this profile as one change. Explain optional features and wait for opt-in. Track manually selected and automatic membership separately. |
| Disable | Preview unused automatic dependencies. Keep manual and still-required entries. Explain any remaining dependent that prevents removal. Preserve files, subscriptions and dormant state. |
| Edit or switch | Persist independent settings, order, pins, providers and policies by game and stable profile ID. Separate configured revision, activated lock and staged candidate. Reject stale writes. A server override applies only to its session. |
| Share or import | Export schema-approved shareable settings, provider selections, membership, order, update rules, explicit pins and portable exact snapshot. Exclude private history, grants, credentials, private settings, paths and saves. Import into a new inactive profile. A snapshot is not a permanent pin. |
| Follow or copy | Follow creator configuration revisions or keep an independent copy. Warn before saving a local edit to a followed profile. On confirmation fork it with new settings references. Cancel leaves no copy. Compare and merge selected changes atomically while preserving unselected edits. Automatic addon updates follow their own settings. |
| Assign a server | Persist an explicit operator assignment across restarts. A fork cannot reassign it. Create a new world only during explicit setup. Missing assignment or a missing eligible world and lock requires maintenance with diagnostics. |
| Clear caches | Release one profile's references, invalidate one package, or clear all disposable caches. Reclaim after readers and GPU work finish. Prevent stale writers from restoring cleared entries. Preserve installations, settings, history and saves. |
| Uninstall unused | Preview package versions and reclaimable bytes. Recheck inactive profiles, sessions, dependencies and recovery leases after confirmation. Skip newly required files. Preserve durable data and provider-owned files. Report actual reclaimed space. |

**Returning on a second device.** Import the eligible profile on a machine
with different display, controls and audio devices. Restore the same player
and world records. Retain the second device's display mode, input hardware,
output and microphone selections. Cancel a join, disconnect and restart
separately. Each path must clear temporary session overrides without
changing either local setup or the saved profile.

**Separate the histories.** Development uses [five completed runs per subject](../organization.md#run-history) by default. The product retains the last **20 committed configurations per profile** plus the last successful activation, counting an overlap once. Start world recovery tests with **two verified checkpoints and the committed journal**. Profile undo creates a new checked revision and never rewinds a player's inventory or a world.

Development outputs belong under the checkout's disposable `.data/`. Installed products need a player-owned library outside that checkout. Keep each package's immutable releases, staging, scratch, rebuildable cache, durable generations and settings separated under its own managed identity. Only declared release files ship. Share rebuildable artifacts within one package when all relevant inputs match. Durable state survives cache clearing and reinstall. Reuse across games requires independent authorization and separate writable state.

## Distribution

Ship separate client, editor and headless dedicated server packages on Windows and Linux initially, then on Apple silicon macOS as a required follow-up. Exercise clean installation, exact content resolution, restart, offline use, update and rollback for each. Confirm a Mac server can run its native worker and load the same gameplay contract without a Metal device, graphical login or editor installation.

**Local first, Steam Workshop immediately afterward.** Local mods must install, validate, update and play without Steam. The [optional Steam client plugin](../upstreams.md#steamworks-compatibility) supplies initialization and callbacks. Workshop publishing, ownership, downloads and installed provider behavior still need their own qualification. Workshop is the primary public desktop provider for games, modes, addons and downloadable profile collections. Complete this workflow before full public launch. Keep free public releases, direct hosting, local imports, private sharing and optional community registries. No second public listing is required. Defer paid content, an integrated editor tool store, shared inventories and cross-game travel.

Evaluate the required Android and iOS follow-ups independently of desktop Workshop. Preserve exact addon identities, full client behavior and equivalent protections. Keep a blocked delivery channel visible even after successful [device tests](acceptance.md#mobile-client-parity). No mobile store approval is assumed.

| Surface | Required workflow |
| --- | --- |
| Editor and CLI | Create or update the intended listing after a local dry run and explicit publishing action. Verify ownership, type, target, package identity, contents, version, licenses, release notes and linked fixes. Reconcile interrupted submissions with the existing listing before retry. A failed update cannot create a duplicate. Keep private server components on a separate route. |
| In-game browser and launcher | Search and filter by type, game, compatible contracts, publisher and version. Show size, dependencies, permissions, support status and progress. **Subscribe** adds to the library only. Use **Play**, **Select mode**, **Enable in profile** or **Import profile** separately. |
| Provider adapter | Wait for a complete provider copy, verify a stable snapshot and ingest it into the owning package. Never execute a mutable provider directory in place. Start over on a concurrent change. Fetch dedicated requirements from the assigned profile without requiring a desktop Steam client. |
| Exact release recovery | Reuse an eligible installed version or an authorized publisher or server mirror. A missing historical pin must name the unavailable release and block only the affected operation. No assumed Workshop archive, substitution or implicit unpinning. |
| Standalone export | Include the runtime, authorized required content, menu and updater. Verify local play, save, restart and mod installation on a clean machine without Steam, launcher, SDK or editor. Test optional Steam features and authorized package reuse separately. Keep identities, licenses, data and permissions scoped to the consuming game. |

## Updates and join

- Default automatic updates on for player, imported, followed and server profiles. Offer **Inherit**, **Auto-update** and **Hold a specific version** per addon. Preserve the owner's setting through import and restart. A manual change of a held version keeps it held. Skip only incompatible changes and their dependent updates. Revalidate the entire remaining graph. Keep unrelated compatible updates moving.
- Stage one coherent revision without changing the running session, current save, advertised lock or provider selection. A new permission waits for explicit policy. A concurrent edit invalidates the candidate. Automatic updates do not schedule a restart.
- At join, compare the server identity, revision, schema, gameplay and required platform artifacts. Show required downloads and the smallest set of conflicting optional local packages to suspend. Keep manual prohibitions in force. Auto-sync every eligible required package and dependency with resumable transfers, bounded staging and verification. Recheck the advertised revision before admission. A changed revision requires resolution again.
- A fresh join can start from an idle menu. For updates, record the intended restart, close admission, notify players, drain writes and take the final checkpoint. Fully restart the affected game processes. A player-only change leaves the remote host running. A shared change restarts the server in maintenance and affected clients at the menu. Suppress ordinary host succession during intentional restart.
- Recheck assignment, pins and policies, migrate a copy of the final checkpoint, perform startup checks and publish the complete lock and matching world together. Advertise only the running revision. Auto-rejoin the same server with fresh admission and a fresh baseline. **Cancel** clears retries and stale callbacks during download, restart and wait.
- Recover an eligible matching pair on failure. Preserve later acknowledged work through forward recovery or a verified lossless reverse migration. Otherwise preserve both histories and stay in maintenance. Record failed candidates to avoid loops. Hot reload belongs only in an isolated editor preview, with complete cohort refresh or clean restart on incompatibility.

## Saves and services

**Persistence.** Keep one authoritative committer for each world history. Permit concurrent independent transactions in hosted services. Queue bounded I/O outside simulation. Key durable records by game, world, package, scope, record and schema. Preserve player ownership, timers, unloaded cells, receipts and cross-package references. Restore missing required versions exactly or migrate an explicit copy. Disabled optional records stay dormant. Verify export, deletion, backup and restore through authorized operations.

1. Look up the caller's receipt by game, world, operation and request ID before applying new-write preconditions. Require matching normalized input and expected revision. Return a completed result only if still permitted. Coalesce matching in-flight retries. Reject conflicting reuse. For a new ID, reserve it and check the parent generation, profile revision, epoch and writer term.
2. Prepare verified immutable generations inside each package. Publish one durable record referencing the entire checkpoint, journal, authority term, locks, settings, migrations and receipt. Acknowledge only after publication. For policies promising crash recovery, first ensure the checkpoint, ordered journal and deduplication receipt are independently recoverable if the active host disappears. Never rely on separate file renames becoming visible together.
3. Recover the committed position and replay each committed change once. Test full disks, mid-write loss, duplicate requests, missing generations, migration failure, interrupted backup, and a player transfer whose response is lost. Restore on a clean host. Preserve all acknowledged progress.

**Retry window.** Publish the supported retry window and retain matching
receipts through it. Persist a sequence floor or retired request epoch so
an expired ID remains stale after its receipt is pruned, including across
restart and host transfer. Drop a transfer reply, retry after a parent
revision change and verify the original outcome. Prune the receipt, repeat
the old ID and verify there is no second debit or credit. An unknown
outcome after timeout needs reconciliation before any new operation.

### One database engine

Use [DuckDB](libraries.md#one-database-engine) for every database role, including offline play and hosted transactions, even if it increases the distribution size. Embed it locally and expose hosted data through Rust services. Separate local and hosted instances, operational records and rebuildable indexes as needed. Preserve independent backups, access rules and retention. Keep source manifests, cooked assets and loose diagnostic logs in their intended formats. The one-engine decision applies whenever those workflows need a database.

| Role | Required trial on the same engine |
| --- | --- |
| Offline player and operator | Install without a hosted dependency, play and save offline, then restore worlds, individual package data, profile versions and inventory. Check interrupted writes, upgrades, stale writers and restart with no network. |
| Launcher and content | Recover installed package and update state, active locks and assignments after interruption. Rebuild asset indexes without changing durable records or immutable releases. |
| Profiling, analytics and reporting | Ingest large traces, aggregate and query reports during gameplay. Bound retention, disk use and interference with saves. Rebuild projections independently. |
| Hosted transactions | Run real concurrent clients against overlapping and disjoint records, including contested inventory and metadata updates. Check isolation, retry, contention, failover, version change, lost replies, durability and backup restoration. Preserve one authoritative outcome per operation. |
| Directory and community services | Batch heartbeats, expire listings, update issues and compatibility links while serving maker dashboards and reports. Verify concurrent edits, privacy, outages, recovery and operating cost. Direct play must survive directory loss. |

**Concurrent work.** Give each writable file one process owner. Inside it, exercise [concurrent DuckDB transactions](https://duckdb.org/docs/current/connect/concurrency) on disjoint records and deliberately contested rows. Keep both sides of an inventory transfer and its retry receipt in the same transaction. On conflict, recheck the expected revision and retry within a limit or report the refusal. Replaying a committed request after a lost reply must return the receipt without moving inventory again. Keep long analytical scans on separate snapshots. A single queue of serialized writes cannot establish hosted concurrency.

Set workload, durability, latency, concurrency, queue and recovery limits before testing. Record footprint, service costs and native packaging by target. Verify offline recovery on actual mobile devices as those clients follow. SQLite and PostgreSQL remain comparison references. Quack is a protocol option and supplies no evidence of workload capacity. If DuckDB misses a required workload, document the measured blocker and bring the tradeoff to Voice before changing scope. Never introduce a second backend implicitly.

One world authority can publish a coherent checkpoint without assuming separate stores commit atomically together. Keep the verified publication record described above. Glaze handles selected document workflows. Bevy handles entity and component serialization. Neither replaces database recovery.

## Hosting and community

Support offline solo, LAN discovery, direct IP, listen hosts and headless dedicated packages. WRECKSHOP owns its directory, issue tracker, compatibility reports and maker dashboards. Provide favorites, friends, invitations, presence and shared collections. Recheck listing freshness, endpoint, capacity, policy and compatibility on admission. Keep independent local paths working when the directory, Steam or an optional registry is unavailable and rights can be verified locally.

**Before joining**, show the game and version, eligible package download
size, population and capacity, rules, compatibility, identity mode and
available direct or relay path. Recheck full, expired, removed and offline
listings. Drop a relay, reconnect the provider and compare the refreshed
choices with the current server. After takeover publish the new destination
and expire invitations that still name the old one.

Steam is the first planned verified identity provider. A game can permit public guests and a server can narrow that choice. Distinguish guests, offline profiles, LAN and verified accounts. Show identity requirements before joining. Keep player identity separate from a display name or listing. Never silently downgrade a verified-only session.

| Listen-host policy | Evidence before offering it |
| --- | --- |
| Save and close | Finish the committed checkpoint, close and reopen the matching session state. |
| Planned transfer | A consenting eligible successor catches up through the final tick. Lose the handoff confirmation after publication. Both hosts consult the durable authority term before writing. Only the recorded winner resumes. The prior owner continues only if the handoff demonstrably did not commit. |
| Automatic crash recovery | One successor recovers the committed checkpoint, receipts and ordered changes. A visible pause and reconnect are allowed. |
| Seamless migration | A ready standby continues interactive play with no visible interruption, lost input, duplicate effect, manual reconnect or lost acknowledged state. Record the worst gap against an uninterrupted run. |

Keep one authoritative history. Verify consent for each transferable record, readiness, recoverability and exclusive authority. If exclusivity is uncertain, stop writes. Test partitions, conflicting claimants, a returning old host, loss of a standby and two participants without an independent decision. Preserve server identity, restrictions and the assigned lock. A successor cannot activate pending updates. Expose supported modes, readiness and changes through the SDK.

**Community reports.** Preview only the affected releases and editable symptoms before sharing. Match issues locally. Merge duplicates with one vote per account and distinct evidence. Preserve access restrictions across affected makers' dashboards. Votes alone trigger no warning. Verification by either an affected developer or an authorized moderator warns matching profiles. Default to **Warn only** with optional blocking of affected updates. Mandatory restrictions always apply. Recheck linked fixes on exact versions, clear only resolved holds and retain recurrence history.

**Example.** Physics Tools 1.0 is pinned. Weld 2.0 needs 2.0, so keep Weld back and stage Paint independently. Two reporters and a repeat still count as two. Test maker and moderator verification separately. A linked Weld 2.1 compatible with the pin advances only after retest and only if eligible. Repeat with a manual hold, server denial, failed fix and revocation.

**Operations.** Provide a headless CLI and role-scoped administration with matching typed operations for configuration, assignments, pins, moderation, restart, backup, restore and diagnostics. Audit actor, reason, scope, expiry and result. Separate server sanctions, private safety reports, delisting, binding withdrawal and appeal. Assign actual service, moderation, publishing, recovery and incident owners before public operation. Document retention, access, capacity and cost.

**Communications.** Plan moderated text, spatial, team and radio voice, Opus, push-to-talk, mute, block, captions and protected indicators. Keep the voice codec, speech inference, audio mixing, captions and screen reader interfaces independently testable.

**Voice transition check.** Join late under packet loss. Change team or
radio channel with audio still queued, unplug capture and playback devices,
then restore them. Mute while captions and synthesis are pending. Verify
visible status, no stale audio, text or synthesized playback and responsive
gameplay throughout. Repeat voice chat without speech packs to prove the
codec and capture path work independently.

### Offline speech

Use [sherpa-onnx](libraries.md#offline-speech) for **both speech recognition and text-to-speech** with CPU ONNX Runtime. English is required at launch. Qualify each target and language pack separately. Evaluate streaming Zipformer for recognition and VITS for synthesis as candidate models. Pin each model, vocabulary, tokenizer, voice, locale and dependency separately. Record size, origin, version, digest, license and distribution rights before shipping each pack. No implicit downloads, author cache, cloud or CUDA requirement.

Provide both approved English packs on offline installation media or in
a pinned local installer bundle. With empty user caches and networking
disabled, install recognition and synthesis separately and together. Test
cold start and cancellation during construction at stage 2. Record quality,
latency and cost at stage 4 and repeat with the final shipped packs.

Test spoken tool selection, local captions and cancellation while building. Keep recording indicators and user control available. Expose only authorized final intents to addons. The server decides shared outcomes. For playback test voice enumeration, locale, volume, rate, pause, resume, stop, status, cancellation and one audible result. Bind requests to the right player, package and session. Stop obsolete work on permission loss, exit or disconnect.

Use a fixed corpus with accents, construction terms and overlapping game audio. Report accuracy, false triggers, first text and first sound, caption delay, intelligibility, memory, CPU and frame impact independently. Test missing or removed packs, interrupted installs, cold start, mute, device changes and repeated cancellation. Preserve text and subtitles and disclose unavailable speech. No silent switch to an OS or online engine. Require separate results for each additional locale and both directions. A dedicated server requires no sound device, microphone, model or inference runtime.

## Activation and recovery

Use the [technical cases](coverage/technical.md) for the exact failure conditions. Treat these as one reproducible player and operator journey.

**Choose the same graph.** Record the resolver version, immutable index, requested roots, channel, normalized IDs, pins, current lock and effective policy. For import, join or restore, try only the exact snapshot until it has been reproduced. In a new solve, respect hard denials and holds, keep packages outside the affected dependency closure fixed, and consider stable releases newest first. For each independent group of requested roots, maximize the number of eligible root updates and then compare candidate versions in stable package order. Backtrack when an apparently newer choice blocks a required edge. A release update cannot silently change configured membership, order or active providers. Show new requirements and recheck the full result before offering it.

Shuffle disk order, provider arrivals and parallel jobs. Include two overlapping constraints, a hold below one update's minimum, an unrelated eligible update, duplicate display names from different publishers, a mandatory cycle, an inactive optional cycle and a search budget exhausted before a solution. Require the same lock, order and winners or the same explained failure with no mutation.

**Exercise optional parts.** A manual alarm needs a working prompt and permission to use its own object. With no compatible sensor it can still ring manually. Expose an optional threshold subscription only after an actual compatible provider and scoped permission are present. Do not promote the optional grant to the whole package. Separately test a scoreboard or HUD replacement under supported, technically permitted but unsupported, and prohibited conditions. Reverse client and operator order independently. Preserve both conflict and support notices and only one active handler per contested slot.

**Verify update rules.** Switch between two profiles with different order and settings. Export one to another installation and reproduce the exact lock before checking for updates. Try both profile defaults against all three per-addon choices. Change the default after staging and restart twice. An inherited choice must follow the new default. An explicit automatic choice stays eligible. A held version stays held. Test manual changes, reenabling updates, stale candidates, missing pins, revoked permissions and an operator reassignment. A downloaded item remains inactive until the relevant selection or authorized activation. Keep the current operating lock independent of the next candidate.

| Interruption | Required result |
| --- | --- |
| Candidate pending | The current session and advertised lock remain intact. Keep only verified staged data. Re-resolve after an edit, changed server revision or policy change. |
| Maintenance or restart | Persist operation, server identity, authority term, intended revision, phase, checkpoint and affected processes. A native supervisor owns the restart. Suppress ordinary host succession, restore exclusive ownership, then inspect the actual durable publication before resuming. |
| Before publication | A failed check, disk exhaustion or lost worker cannot acknowledge a change. Keep the prior eligible lock and state. A staged directory is insufficient evidence of activation. |
| After publication, reply lost | Check the authorized receipt before retrying a write. Match actor, experience, world, operation ID, normalized payload and revision. Coalesce duplicate requests and return the same result. Reject a changed payload. A timeout alone leaves the outcome unknown. |
| Active host lost immediately after acknowledgment | For a recovery policy, restore the independently recoverable checkpoint, journal and receipts on one eligible successor. Repeat an inventory transfer request. Verify one debit, one credit and one receipt. Obtain fresh admission and baselines. |
| Later progress or profile undo | Preserve newer acknowledgments, including after a crash. Recover forward or prove a lossless reverse migration on copies. Never pair an older save with the newer lock. If neither works, retain both histories in maintenance. |
| Missing committed data or withdrawn rights | Stop affected admission or use. Report the exact generation, reason and next recovery action. A mirror, rollback or successor cannot reinstate a revoked release. Distinguish mandatory withdrawal from delisting or an unverified report. |
| Cancel during download or while waiting for server | Return to the menu. Invalidate callbacks and reconnect attempts. Restore temporarily suspended local choices. Restart only the intended operation on deliberate retry. |

**Check publication under load.** Bind each write to the active epoch, writer term and expected parent. Preserve prior readable generations while preparing the next. Recheck the active writer and parent at the one durable publication point. Keep readers, backups and outstanding work attached to their exact generations until finished. Measure commit and tick tails, queue age and depth, memory, disk and restore time at a declared supported load. Repeat separately at the 128-builder stretch workload without relaxing correctness.

**Restore on a clean machine.** Start with two verified checkpoints and their committed journal. Include a cross-cell move, rotating support, sleeping stack, parked vehicle, held tool, pending respawn and dormant optional addon. Interrupt during a cell move. Restore one object with its original stable ID, references and ownership. Carry receipts, timer deadlines, setting revisions, field migrations and inactive records through two independent dry migrations. Compare restored results and retry after interruption. Do not activate gameplay while migrating. Recheck a returning provider and distinguish an optional cosmetic panel from a required weld provider or ownership check. Preserve credentials separately from backup data.

**Operate during outages.** Test local play, cached eligible packages, direct join and backup recovery independently of Steam, directory, registry and hosted-service availability. Test the approved downloader's proxy, redirect, certificate, resume, cancellation, size and status handling. Report access or service failures without switching to a weaker path. Projects cannot install database extensions or contact the hosted database directly. Treat derived indexes and reporting data as rebuildable. Keep microphone content, private membership, credentials and machine paths out of ordinary reports.
