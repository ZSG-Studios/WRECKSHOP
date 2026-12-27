# Packages, distribution and world operations

[Plan](README.md) · [Creator tools](editor.md) · [Runtime](runtime.md) · [Acceptance](acceptance.md)

This design adapts the player and creator workflows in EGP Master §§3–5, 7, 10–11, 16, 22–23 and Technical §§4–6. The [existing catalog](../../game/runtime/addon-host/mod.rs) only reads embedded movement definitions. WRECKSHOP still needs the release format, resolver, installed library, updater and services below. Trial details such as retention counts and service providers independently.

## One package model

Keep the editable [realm layout](../design.md#package-layout). Produce an immutable release manifest from those inputs. Give a playable experience one root and start scene. A mode supplies rules and compatible provider slots under that root. An addon supplies independently selectable behavior, services or content. A collection describes a portable profile. A trusted editor extension has its own local installation path outside that model.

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
| Required client lock | Required client code, assets, WESL, rights and target variants | Each client verifies its own approved bytes. Windows, Linux and Mac variants may differ. |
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

**Separate the histories.** Development uses [five completed runs per subject](../organization.md#run-history) by default. The product retains the last **20 committed configurations per profile** plus the last successful activation, counting an overlap once. Start world recovery tests with **two verified checkpoints and the committed journal**. Profile undo creates a new checked revision and never rewinds a player's inventory or a world.

Development outputs belong under the checkout's disposable `.data/`. Installed products need a player-owned library outside that checkout. Keep each package's immutable releases, staging, scratch, rebuildable cache, durable generations and settings separated under its own managed identity. Only declared release files ship. Share rebuildable artifacts within one package when all relevant inputs match. Durable state survives cache clearing and reinstall. Reuse across games requires independent authorization and separate writable state.

## Distribution

**Local first, Steam Workshop immediately afterward.** Local mods must install, validate, update and play without Steam. Workshop is the primary public provider for games, modes, addons and downloadable profile collections. Complete this workflow before full public launch. Keep free public releases, direct hosting, local imports, private sharing and optional community registries. No second public listing is required. Defer paid content, an integrated editor tool store, shared inventories and cross-game travel.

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

**Persistence.** Keep one authorized writer per writable store. Queue bounded I/O outside simulation. Key durable records by game, world, package, scope, record and schema. Preserve player ownership, timers, unloaded cells, receipts and cross-package references. Restore missing required versions exactly or migrate an explicit copy. Disabled optional records stay dormant. Verify export, deletion, backup and restore through authorized operations.

1. Check a caller's stable operation ID, normalized input, expected parent and current rights. Identical retries can recover the earlier authorized result. Reject a conflicting reuse.
2. Prepare verified immutable generations inside each package. Publish one durable record referencing the entire checkpoint, journal, authority term, locks, settings, migrations and receipt. Acknowledge only after publication. Never rely on separate file renames becoming visible together.
3. Recover the committed position and replay each committed change once. Test full disks, mid-write loss, duplicate requests, missing generations, migration failure, interrupted backup, and a player transfer whose response is lost. Restore on a clean host. Preserve all acknowledged progress.

**Storage trials.** Carry forward EGP's DuckDB proposal for local data and a separately operated service. Compare SQLite locally and PostgreSQL for hosted transactions. Qualify a matched Quack trial independently if useful. Set durability, latency and recovery budgets before running the comparison. Measure concurrent transfers, checkpoints, writer changes, outage recovery and bounded queues. Keep analytics and indexes rebuildable, away from live saves. No database has been selected in the current WRECKSHOP build.

## Hosting and community

Support offline solo, LAN discovery, direct IP, listen hosts and headless dedicated packages. WRECKSHOP owns its directory, issue tracker, compatibility reports and maker dashboards. Provide favorites, friends, invitations, presence and shared collections. Recheck listing freshness, endpoint, capacity, policy and compatibility on admission. Keep independent local paths working when the directory, Steam or an optional registry is unavailable and rights can be verified locally.

Steam is the first planned verified identity provider. A game can permit public guests and a server can narrow that choice. Distinguish guests, offline profiles, LAN and verified accounts. Show identity requirements before joining. Keep player identity separate from a display name or listing. Never silently downgrade a verified-only session.

| Listen-host policy | Evidence before offering it |
| --- | --- |
| Save and close | Finish the committed checkpoint, close and reopen the matching session state. |
| Planned transfer | A consenting eligible successor catches up through the final tick. A failed transfer leaves the current owner in control when available. |
| Automatic crash recovery | One successor recovers the committed checkpoint, receipts and ordered changes. A visible pause and reconnect are allowed. |
| Seamless migration | A ready standby continues interactive play with no visible interruption, lost input, duplicate effect, manual reconnect or lost acknowledged state. Record the worst gap against an uninterrupted run. |

Keep one authoritative history. Verify consent for each transferable record, readiness, recoverability and exclusive authority. If exclusivity is uncertain, stop writes. Test partitions, conflicting claimants, a returning old host, loss of a standby and two participants without an independent decision. Preserve server identity, restrictions and the assigned lock. A successor cannot activate pending updates. Expose supported modes, readiness and changes through the SDK.

**Community reports.** Preview only the affected releases and editable symptoms before sharing. Match issues locally. Merge duplicates with one vote per account and distinct evidence. Preserve access restrictions across affected makers' dashboards. Votes alone trigger no warning. Verification by either an affected developer or an authorized moderator warns matching profiles. Default to **Warn only** with optional blocking of affected updates. Mandatory restrictions always apply. Recheck linked fixes on exact versions, clear only resolved holds and retain recurrence history.

**Example.** Physics Tools 1.0 is pinned. Weld 2.0 needs 2.0, so keep Weld back and stage Paint independently. Two reporters and a repeat still count as two. Test maker and moderator verification separately. A linked Weld 2.1 compatible with the pin advances only after retest and only if eligible. Repeat with a manual hold, server denial, failed fix and revocation.

**Operations.** Provide a headless CLI and role-scoped administration with matching typed operations for configuration, assignments, pins, moderation, restart, backup, restore and diagnostics. Audit actor, reason, scope, expiry and result. Separate server sanctions, private safety reports, delisting, binding withdrawal and appeal. Assign actual service, moderation, publishing, recovery and incident owners before public operation. Document retention, access, capacity and cost.

**Communications.** Plan moderated text, spatial, team and radio voice, Opus, push-to-talk, mute, block, captions and protected indicators. Keep recognition and synthesis local. Require offline English speech at launch, with separately verified model packs. Trial sherpa-onnx and CPU ONNX Runtime with English Zipformer and VITS as EGP candidates. Verify model rights, accuracy, delay, intelligibility, memory, cancellation, lost devices and missing models. Keep text and subtitles usable. Expose only permitted final intents to addons. No microphone or inference dependency belongs on a dedicated server.
