# Technical Specification review

[Review index and method](README.md) · [Plan](../README.md) · [Source record](../audit.md#source-record)

Source `EGP-Technical-Specification.md` at Git blob `e0812e74624c3530e27b8b15a7b0f95df00f4ed1`. The 522 original lines include 275 content lines. Each decision below adds detail to the linked section. Headings preserve the source topic for navigation. They carry no approval of the old design.

## T1 · EGP · Runtime and creator technical specification

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 3 | History | Identify Draft 11 as design and acceptance input, not implementation evidence. | [Source record](../audit.md#source-record) |
| 5 | History | Cross-reference the controlling product review, embedded audit, shader and older scenarios. | [Source record](../audit.md#source-record) |
| 7 | Keep | Build co-op play, independent sensor and alarm, replace mode and run unchanged on listen, dedicated and standalone. Sandbox gets equal costs and checks. | [Core game independence](../acceptance.md#core-game-independence) |
| 9 | Adapt | Keep the actual movement wire stable. Treat new names, envelopes and schedules as engineering proposals. | [What governs this plan](../README.md#what-governs-this-plan) |

## T11 · 1 · Execution and build boundaries

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 13 | Adapt | Register trusted features with explicit startup dependencies. Record purpose, platform, path, closure and owner for private native artifacts. | [Who owns what](../runtime.md#who-owns-what) |
| 17 | Adapt | Keep built-in native authoring, Git, import, panels and publishing in the Rust GPUI/Bevy editor. Creator tools run as Wasm through scoped authoring operations. Use isolated stock preview and inert metadata on open. | [Editor modules](../editor.md#editor-modules) |
| 18 | Keep | Match listen and dedicated authority while retaining ordinary client permissions. Test independent exports without Steam, launcher, compiler or host .NET. | [Who owns what](../runtime.md#who-owns-what) |
| 19 | Adapt | Explicit headless profile uses Rapier, navigation, guests, admin and storage. Verify direct sessions without display, GPU, mic, speech, editor or desktop Steam. | [Who owns what](../runtime.md#who-owns-what) |
| 20 | Adapt | Separate Wasm, decode, shader work and inference. Daybreak verifies bounded inputs, cancellation, restricted process access and no live GPU in content workers. | [Who owns what](../runtime.md#who-owns-what) |
| 21 | Adapt | Use a native supervisor for consent, restart and reconnect. Keep platform trust independent. Exclude package paths from application library discovery. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 22 | Keep | Author-only compilation and editor/CLI parity. Downloaded content never installs build tools or runs build scripts. Resolve approved runtime dependencies separately. | [Creator workflows](../editor.md#creator-workflows) |
| 23 | Adapt | Keep operations outside games in independent Rust services using DuckDB as for local state. No direct client database access or second Workshop history. Test independent service failures. | [Hosting and community](../packages.md#hosting-and-community) · [One database engine](../packages.md#one-database-engine) |
| 25 | Adapt | Cargo owns Rust and Xmake coordinates targets. Audit artifact-specific modules, registrations, libraries, worker lists, settings, resource types and files. Keep editor dependency direction inward and private FFI explicit. | [Release decisions](../acceptance.md#release-decisions) |
| 27 | Adapt | Separate output profiles and local versus CI parity. Only a trusted development launch opens preview control. Distinguish compilation, links, startup and behavior. No legacy generated prerequisites. Creator tools remain Wasm and production flags cannot enable authoring operations. | [Release decisions](../acceptance.md#release-decisions) |
| 29 | Adapt | Initialize supervision, schemas, policy, storage and transport before assets, guests and world. Exercise every partial failure cold and upgraded. Drain, checkpoint and release in dependency order. | [Native Bevy design](../core.md#native-bevy-design) |

## T31 · 2 · Public ABI and isolated execution

### T33 · Schemas and call boundaries

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 35 | Adapt | Use Rust internally and private FFI where required. Gameplay and distinct authoring SDK operations share the versioned Wasm exchange, fixed-width records and generated language bindings. WIT remains tooling. Keep role grants separate. No native creator DLL, raw engine object or independent language host. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 39 | Keep | Assign stable operation IDs and major/minor versions. Specify side, phase, fields, units, defaults, audience, owner, effects, budgets, rights, errors and deprecation. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) · [Compatibility and values](../abi.md#compatibility-and-values) |
| 40 | Keep | Specify version, size, count, sequence, alignment, encoding, numeric range, optional fields and errors for future typed batches. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 41 | Keep | Host binds connection and worker, instance generation, exact release, world, phase, request, tick, reservation and policy. Actor never comes from guest authority. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 42 | Keep | Check typed opaque handles on calls, callbacks and completion for generation, scope, rights, expiry and phase. Never persist transient identity. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 43 | Keep | Return one terminal result with reason, cost, optional source span and commit tick. Distinguish refusal, expiry, invalid input, budget, deadline, cancellation, incompatibility and unavailable service. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) · [Commands and completion](../abi.md#commands-and-completion) |
| 45 | Keep | Negotiate required and optional features. Require bounded nonoverlapping validated data, full preflight and current rights before effects. End borrows before guest execution, memory growth or IPC. Preserve unrelated transactions. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) · [Cost of a call](../abi.md#cost-of-a-call) |
| 47 | Keep | Daybreak owns immutable input, host-controlled fields, explicit initialization, metering before execution and rejection of undeclared entries, duplicates and implicit starts. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 49 | Keep | Discard all speculative effects of an interrupted batch. Retain costs and independent transactions. Separate call, tick and outstanding limits. Postcommit failures do not reverse actions. | [Required fault evidence](../runtime.md#required-fault-evidence) |
| 51 | Keep | Bind one snapshot, term, operation, policy, providers, versions and deadline. Order asynchronous decisions deterministically. Reject late or changed inputs and reissue as a new attempt. Deduplicate notifications. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 53 | Keep | Grab validates actor, target and rights, commits one token and action and replays the receipt. Reject a recycled body and an old disconnect releasing a newer grab. | [Network and authority](../runtime.md#network-and-authority) |
| 55 | Keep | Typed bulk reads and sparse notifications preserve privacy. Bound asynchronous chains, retain original actor and narrow grants. No recursive waits or implicit access through optional services. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 57 | Keep | Generate distinct use, attach, field, message, check and modifier rights. Validate invocation, precision, rounding and overflow. Test empty exports separately from closed loading and missing providers. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 59 | Keep | Return ordered ray and shape results including misses. Bound additional instances and jobs, cancel stale work and restore from explicit state. Account for interpreter and toolchain costs. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |

### T61 · Worker contract

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 63 | Keep | Daybreak requires pinned workers with effective OS isolation before content admission and independent proof on each device family. A single mechanism is insufficient. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 64 | Keep | Keep private stores and distinct processes for differing access or data boundaries. Prove safe reuse, limited immutable resources and private output. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 65 | Keep | Reserve compute, memory, host work, IPC, expansion, GPU and network capacity per package, publisher workload, session and machine. Require independent deadline, cancellation and supervision evidence. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 66 | Keep | Invalidate generation and pending work on failure. Restore committed records only. Notify dependents, deny absent guards, limit private diagnostics and recover repeated failures at menu or maintenance. | [Required fault evidence](../runtime.md#required-fault-evidence) |
| 67 | Keep | Verified Wasm remains authoritative. Keep executable compilation inside the current worker, recompile on loss and require separate review before enabling persistent native caches. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

### T69 · Required EGP-Wasm reference cases

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 71 | Keep | Keep v2 as a fixed scalar fixture independent of SDK version. Run the same module in comparison and production service tests. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 73 | Adapt | Use current unsuffixed exports, 64 private bytes, 48 little-endian exchange bytes and signed offsets 24 and 28. Zero rejects. Unexpected size, trap and invalid span fail. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 77 | Keep | Preserve size, version and nonzero owner, generation and next sequence in both directions. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 78 | Keep | Intersect movement 1, read 2 and contact 4 with grants. Allow mask zero and reject unknown bits. Echo the effective mask. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 79 | Keep | Bound X to ±9,000 mm and direction to ±1. Zero withheld inputs and reverse the signed field order on response. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 80 | Keep | Advance steps once and hits once per granted entry. Acknowledge the bit and keep reserved words zero. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 82 | Keep | Exercise owner 7, generation 3, sequence 11, rights 5 and hidden X of 750 with previous counters 4 and 1. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 85 | Keep | Encode masked X zero before direction −1 and begin-touch one. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 86 | Keep | Expect direction −1 before zero, steps five, hits two and acknowledgment one. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 89 | Keep | Refuse leaked position, stale generation, changed sequence, bad count or overflow without state change. Retry once, block replay and test independently authorized intentional movement separately. | [Required fault evidence](../runtime.md#required-fault-evidence) |
| 91 | Trial | Group trial uses a 16-byte length/version/count/zero prefix and 1–16 distinct ordered owners, 16 + 48 per owner up to 784 bytes. Reject bad final, duplicate, stale or reordered entries atomically. Compare against isolated scalar control. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 93 | Trial | Exercise sixteen pure transitions with two resident stores and one cold wake per frame. Renew generations and preserve counters. Keep managed objects and closures resident without proven state migration. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

### T95 · Language adapters and budgets

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 97 | Keep | Pin Luau compiler, Wasm interpreter and payload. Keep QuickJS states private and JS and emitted TS payloads separate. Time type checks separately. No ambient loading or native execution. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 99 | Keep | External net11.0 libraries pair private side-specific managed payloads with exact untrimmed Wasm runtime. No host assembly execution or native probing. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 101 | Keep | Compare EGPD v1 framing, 1–32 entries and 4 MiB total. Check declared name and image lengths, four-byte zero padding, ASCII .dll identities 5–127 bytes, managed-only images, ordering, duplicates, collisions and trailing data. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 102 | Adapt | Entry first, then ordinal private libraries. Use existing unsuffixed allocation and load exports after initialization. Keep internal scratch bookkeeping separate from the 48-byte exchange. | [Moving the guest contract](../audit.md#moving-the-guest-contract) |
| 103 | Adapt | Require pinned runtime major at least 11, GC survival, isolated counters, healthy peer and feature-by-feature results. Distinguish lab masks from the current stricter 0xffff fixture. Diagnostic fuel is no production limit. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 105 | Trial | Reproduce one private instance, memory and table with 65,536 elements as a reference. Report current table limits and independent time and host budgets. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 109 | Trial | Compare one 64 KiB page for direct movement and two for full C++. Reference setup and first call each use 100 million fuel and 100 epochs. Warm uses 100,000 and ten epochs. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 110 | Trial | Compare 4 MiB interpreter stores and 2 MiB Luau allocator against ordinary call budgets. Include payload and interpreter cost. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 111 | Trial | Compare 40 MiB managed and 16 MiB ordinary module files separately from 64 MiB managed memory. Reference boot 300 million fuel, 100 epochs per setup phase, first call 100 million and warm 100,000. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 113 | Keep | Active private commit target of 2 MiB is distinct from payload, module and store limits. Measure elapsed cost and interruption separately. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 115 | Keep | Generate field and error vectors for all eleven bindings. Vary phase, grants, workers, size, growth, IPC, delays and absence. Require named failures, no unauthorized effects and unchanged supported binaries. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) · [Binding acceptance](../abi.md#binding-acceptance) |

## T117 · 3 · World, scheduler and content

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 119 | Adapt | One authoritative Bevy world. Save, replicate and correct schema state and inputs only. Rebuild volatile guest views from those records. | [Native Bevy design](../core.md#native-bevy-design) |
| 121 | Adapt | Compare table and sparse data for actual workloads. Distinguish persistent, live and connection identities. Preserve pose and identity through cell transfer. Dynamic roots use joints. | [World services](../runtime.md#world-services) |
| 123 | Keep | Reserve capacity and validate links before a structural batch. Keep provisional IDs local until success. Test failed spawns, iteration invalidation, bounded registrations and exhausted generation retirement. | [Before the first session](../runtime.md#before-the-first-session) |
| 125 | Adapt | Use metres, kilograms, seconds, radians, right-handed Y-up and −Z forward. Label displayed degrees. Specify UTF-8, xyzw quaternions, column vectors and GPU memory layout. Check winding, normals, depth, headings, far origin, shear and scale across SDKs. | [World services](../runtime.md#world-services) · [Compatibility and values](../abi.md#compatibility-and-values) |
| 127 | Keep | Track each reader independently across enables, partial buffers, sparse edits, removal and reuse. Preserve field IDs through renames, migrate units, defaults and types, retain unknown optional fields and reject unknown required fields before activation. Keep undo independent of tracing. | [World services](../runtime.md#world-services) |
| 129 | Keep | Persist timer identity, target, simulation due time, event version, cause and cancellation. Recheck authority on delivery. Preserve five simulated seconds through pause, rate change and restore without duplicate action. | [World services](../runtime.md#world-services) |
| 133 | Keep | Resolve session generations before collecting inputs, corrections, cancellations and recorded completions. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 134 | Keep | Apply prior structural changes before freezing read views and assigning independent batches. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 135 | Keep | Guard, modify and reserve expensive requests before deciding AI, animation and movement work. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 136 | Keep | Step authorized spaces once and canonicalize queries and contacts. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 137 | Keep | Write back and update descendants before post-step actions. Defer new structural work without another live solve. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 138 | Keep | Publish immutable per-consumer views with pinned lifetimes and bounded backpressure. Slow display must not block the world indefinitely. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 140 | Keep | Budget all processes and libraries. Respect thread affinity, deadlines and fairness. Coalesce obsolete presentation only. Record external delivery ticks and logical order. | [World services](../runtime.md#world-services) |
| 142 | Keep | Track scheduled, started, completed and pending work. Return busy before resource exhaustion. Test held readers, slow receivers, stalled disk and rendering and cancellation with pinned views. | [World services](../runtime.md#world-services) |
| 144 | Keep | Attribute pressure and misses. Shed background work before new heavy physics. Record explicit last-resort rate changes, effective tick and automatic recovery. No relaxed qualification. | [World services](../runtime.md#world-services) |
| 146 | Keep | Resolve editable conflicts before cook. Stage whole cells with inverse data, pinned dependencies and cancellation. Exercise rename, reversed border crossings, persistent players and pending path retirement. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 148 | Keep | Publish only fully linked groups. Distinguish construction from restore and one activation notice per generation. Remap repeated instances. Cancel old subscriptions and avoid duplicate inventory. | [World services](../runtime.md#world-services) |
| 150 | Keep | Separate visibility and simulation readiness. Pin predicted routes and structures, gate crossing and expose failure. Declare unloaded-time policy. Test reversal, low memory, map changes, cross-cell undo and missing collision. | [World services](../runtime.md#world-services) |
| 152 | Keep | Validate source, thumbnails and cooked asset limits including decoded geometry and keys. Recheck normalized results. Use namespaced stable IDs and shared collision identity across graphical variants. | [First import](../editor.md#first-import) |
| 154 | Keep | Show renamed, reordered and ambiguous subassets with preview of LODs, skinning, events, units and colors. Mark last good output stale. Specify curve, gradient and spline sampling. | [First import](../editor.md#first-import) |

## T156 · 4 · Package identity, profiles and delivery

### T158 · Release envelope

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 160 | Keep | Bounded manifest and enumerated payloads with separate integrity evidence. Daybreak owns validation. Reject undeclared files, duplicate fields and native or executable archive paths. Approval remains role-specific. | [One package model](../packages.md#one-package-model) |
| 164 | Keep | Record format, publisher, ID, kind, immutable release, API interval, contact and provenance. Reject conflicting bytes at the same identity. | [One package model](../packages.md#one-package-model) |
| 165 | Keep | Assign one root. Declare mode slots, identity and host rules, provider parts, permissions and support policy. Distinguish linked libraries and data-only content. | [One package model](../packages.md#one-package-model) |
| 166 | Adapt | Identify per-side guests, runtime, private payload, public content, target, sizes, hashes and full WESL closure. Keep private server artifacts in the restricted record. | [One package model](../packages.md#one-package-model) |
| 167 | Keep | Check behavior, field, side, permission, state migration, protocol, device and budget requirements. Explain every unknown required version. | [One package model](../packages.md#one-package-model) |
| 168 | Keep | Record roles, provenance, notices and withdrawal identity. Exclude secrets, tickets and developer paths. | [One package model](../packages.md#one-package-model) |
| 169 | Keep | Keep app, item, origin, availability, delivery and retries in provider records. Names and subscription order cannot determine authority. | [One package model](../packages.md#one-package-model) |
| 171 | Keep | Identify finalized artifacts by release, role, ID and target. Keep detached metadata separate and reject contradictions for the same binding. | [One package model](../packages.md#one-package-model) |
| 175 | Keep | Require equal shared policy, behavior, schema, ordered providers, gameplay settings and collision identity without private fields. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 176 | Keep | Keep authority modules and references private. Bind exact lock, journal position and checkpoint by a separate publication record. | [Saves and services](../packages.md#saves-and-services) |
| 177 | Keep | Clients verify target-specific code, assets, shaders and dependencies under the same gameplay identity. Different OS asset digests can be valid. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 178 | Keep | Local overlay records restrictions and suspended choices. It cannot alter shared authority, imports or permissions. | [Updates and join](../packages.md#updates-and-join) |
| 180 | Adapt | Test distinct target artifacts against one shared contract with four launch desktop pairs and nine after the Mac follow-up. Repeat on mobile. Reject changed collision data, missing modules and incompatible schemas. Headless checks cannot prove device output. | [Updates and join](../packages.md#updates-and-join) · [Products and systems](../README.md#products-and-systems) |
| 182 | Keep | Keep local identities distinct and validate the same package rules everywhere. Daybreak owns lineage, conflicting release, delegation and revocation requirements. Installed bytes alone grant no rights. | [One package model](../packages.md#one-package-model) |
| 184 | Keep | Preserve trusted policy continuity and cached withdrawals offline. Separate local, publisher, server and mirror roles. Test changed origin, stale metadata, delisting versus revocation and withdrawal while staging. | [One package model](../packages.md#one-package-model) |
| 186 | Keep | Separate discovery, graph solve and activation. Resolve required edges and independent optional providers before operation rights, order, conflict notices and immutable lock. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 188 | Keep | Version the resolver and input index. Replay exact locks. For new solves preserve unaffected packages and holds, maximize independently eligible root updates then compare compatible version vectors by stable ID and channel. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 190 | Keep | Shuffle folders, arrivals and workers. Exercise overlap, pins and unrelated progress, required and dormant optional cycles, equal names and budget exhaustion. Expect identical success or explained failure without mutation. | [Resolution and permissions](../packages.md#resolution-and-permissions) |

### T192 · Installation boundaries

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 194 | Adapt | Host derives installation destinations from identity. Keep checkout .data disposable and distinguish per-installation caches. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 197 | Adapt | Use a separate identity-scoped installed root per package. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 198 | Keep | Keep only immutable declared files in each digest-specific release. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 199 | Keep | Separate incomplete downloads and candidates by transaction. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 200 | Keep | Scope temporary conversion and compiler work by worker generation. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 201 | Keep | Store versioned payloads by game and durable scope. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 202 | Keep | Key settings by game and stable profile ID. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 203 | Adapt | Rebuildable artifacts alone belong in package caches. Keep player state outside the disposable checkout. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 206 | Keep | Daybreak verifies per-root containment, identity stability, name collisions and dependency read scopes. Limit catalogs to references. No direct sibling access. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 208 | Keep | Wait for complete stable provider snapshots. Retry changes during ingestion. Keep protected versions. Do not link to mutable provider data or count it in local reclaim. | [Distribution](../packages.md#distribution) |
| 210 | Keep | Only operator assignment drives dedicated delivery. Test interruption, restart after provider cleanup, missing pin, lost entitlement and operation without desktop Steam. Client suggestions cannot reassign. | [Distribution](../packages.md#distribution) |
| 212 | Keep | Bound transfer, reservations, retries and time. Daybreak reviews remote destinations, redirects, private routes and credentials. Recheck exact bytes on resume, cancel old responses and handle disk exhaustion. | [Distribution](../packages.md#distribution) |
| 214 | Keep | Verify clean standalone offline play, local mods, restart and save without launcher, SDK or Steam. Add and remove optional provider. Explain unavailable online actions. | [Distribution](../packages.md#distribution) |
| 216 | Keep | Verify cross-install permission and version again. Read lease or verified import only. Test denied reuse, missing pin and original removal during reads without sharing writable data. | [Distribution](../packages.md#distribution) |
| 220 | Keep | Subscribe to the library without launching or editing profiles. Preserve active state on provider failure. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 221 | Keep | Manually selected root and required graph enable together. Keep recommendations opt-in and show blocking cause and remedy. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 222 | Keep | Warn about automatic orphans. Keep shared and manual items, refuse still-required disable and never uninstall as a side effect. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 223 | Keep | Restore each profile's policy and settings. Stage complete edits by revision. Never mutate a running lock. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 224 | Keep | Export approved configuration and exact snapshot. Preview exclusions. Import inactive. Missing releases prevent activation. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 225 | Keep | Warn before a local save creates a confirmed independent fork. Keep the follower intact through cancellation or automatic updates. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 226 | Keep | Preview field selections against a named source revision. Validate the resulting copy atomically and protect unselected customizations. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 227 | Keep | Respect profile, package and global cache scopes. Reclaim after reader release. Preserve installation, settings, locks, history and saves. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 228 | Keep | Preview reclaim, confirm and recheck every dormant and active reference. Skip newly used items and preserve data and subscriptions. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 230 | Keep | Field-level portable allowlist with nested validation. Unknown and secret-derived data remain private. Keep temporary server overrides out of saved preferences. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 232 | Keep | Local history restore and reordering count as edits. Fork independent settings, omit authority records and retain the edit base through upstream changes. Change server assignment explicitly with its matching lock and world. | [Profiles and storage](../packages.md#profiles-and-storage) |

### T234 · Update precedence

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 236 | Keep | Mandatory refusals override technical support preferences. A lack of endorsement alone cannot prevent permitted use. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 237 | Keep | Re-solve after the minimum optional suspension. Show causes and changed winners. Block mandatory conflicts. Restore the committed profile on all exit, cancel and process recovery paths. | [Updates and join](../packages.md#updates-and-join) |
| 238 | Keep | Automatic default, per-package override and explicit hold remain independent of profile subscriptions and exact import snapshot. | [Updates and join](../packages.md#updates-and-join) |
| 239 | Keep | Freeze affected proposals, preserve held versions, retry stale profiles and stage one complete solution for remaining eligible updates. | [Updates and join](../packages.md#updates-and-join) |
| 240 | Keep | Only maker or moderator verification warns. Apply the local optional hold, recheck exact fixes and retain recurrence history without uploading the profile. | [Hosting and community](../packages.md#hosting-and-community) |
| 241 | Keep | Keep twenty revisions and last successful activation by reference. Protect needed installed copies. Exact restore remains conditional on current rights and availability. | [Profiles and storage](../packages.md#profiles-and-storage) |

## T243 · 5 · Persistence and restart protocol

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 245 | Adapt | One writer commits each world history. Exercise concurrent hosted DuckDB transactions within the owner process. Use typed operations, scoped records and revision checks. No raw SQL, extension installation or implicit scope changes. | [Saves and services](../packages.md#saves-and-services) · [One database engine](../packages.md#one-database-engine) |
| 247 | Keep | One durable record publishes verified generations. Never infer atomicity across separate DuckDB stores. | [Saves and services](../packages.md#saves-and-services) · [One database engine](../packages.md#one-database-engine) |
| 249 | Keep | Check matching authorized receipts before new-write preconditions. Coalesce identical in-flight retries. Reject changed input or expired IDs. For new writes bind operation, parent generation, epoch, term, profile ID and revision. Reject stale parents. | [Saves and services](../packages.md#saves-and-services) |
| 250 | Keep | Prepare, verify and durably persist per-owner data and directory changes. Preserve readable prior generation. Staging alone confers no visibility. | [Saves and services](../packages.md#saves-and-services) |
| 251 | Keep | Recheck writer and parent in the publication commit. Include receipt, checkpoint, journal tail, lock, settings, migrations and all generation references or change nothing. | [Saves and services](../packages.md#saves-and-services) |
| 252 | Keep | Confirm only after durability and any promised successor guarantee. Keep bounded deduplication, defer dependent actions visibly and keep disk waits off the tick. | [Saves and services](../packages.md#saves-and-services) |
| 253 | Keep | Load the committed pointer, verify the whole set and replay committed deltas in order. Protect retained preparations and stop on committed corruption without silent rollback. | [Saves and services](../packages.md#saves-and-services) |
| 255 | Keep | Back up a pinned generation, player IDs, journal and owner-scoped records. Omit credentials and caches. Exercise a clean host. Operator controls access and retention. | [Saves and services](../packages.md#saves-and-services) |
| 257 | Keep | Check the full migration path including dormant cells, timers, settings, links and receipts. Convert on isolated copies without live effects. Compare two runs and test retry idempotence. | [Saves and services](../packages.md#saves-and-services) |
| 259 | Keep | Keep inactive records dormant. Recheck before reactivation. Block required removals until explicitly migrated. Distinguish a cosmetic panel, weld provider and ownership guard. | [Saves and services](../packages.md#saves-and-services) |
| 261 | Keep | Match principal, game, world, operation and request ID to normalized input and expected revision. Recheck disclosure. Reject obsolete sessions and conflicting reuse. Retry a lost reply after the parent changes. After pruning, restart or transfer and reject the expired ID without a second debit or credit. Test disconnect and competing writers. Reconcile timeouts. | [Saves and services](../packages.md#saves-and-services) · [Activation and recovery](../packages.md#activation-and-recovery) |
| 263 | Keep | Retain two verified checkpoints plus journal for trials. Recover sleeping and stacked bodies, parked vehicle, held tool and pending respawn. Test accelerated time and separate unacknowledged risk from receipts. | [Saves and services](../packages.md#saves-and-services) |
| 267 | Keep | Disk exhaustion or worker loss before publication preserves old state and yields no success. | [Saves and services](../packages.md#saves-and-services) |
| 268 | Keep | Lost postcommit reply returns the same receipt with one transfer, grant and journal entry. | [Saves and services](../packages.md#saves-and-services) |
| 269 | Keep | After a crash before readiness, retain the prior eligible lock and revalidate the candidate. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 270 | Keep | Concurrent pin or permission changes invalidate staging and force a fresh solve. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 271 | Keep | Stop admission on missing or corrupt committed content. Identify generation and require full recovery. | [Saves and services](../packages.md#saves-and-services) |
| 272 | Keep | Readers and backups protect live and referenced generations against concurrent cleanup. | [Saves and services](../packages.md#saves-and-services) |
| 274 | Keep | Owner chooses restart. Drain, checkpoint, replace affected processes, validate on a copy, publish and rejoin only the intended identity. Exercise maintenance and download cancellation. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 276 | Keep | Persist operation, target, term, phases, revisions and checkpoint. Read publication before resume, suppress normal succession, recover exclusive authority and prevent replay. Test both sides of publication and late operator edits. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 278 | Keep | After a durable post-upgrade transfer, preserve that operation and receipt forward or through a proven reverse migration. A lost reply, crash and profile undo cannot erase it. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 280 | Keep | Distinguish binding blocks from withdrawal of discovery or reports. Stop pending and live use safely. Refuse revoked versions on rollback, mirror, succession and restart without downgrade. | [Updates and join](../packages.md#updates-and-join) |
| 282 | Keep | Freeze code, order and permission ceiling. Advance live policy independently for bans, roles and consent. Recheck delayed work and guard access immediately. Expansion needs reactivation. | [Resolution and permissions](../packages.md#resolution-and-permissions) |

## T284 · 6 · Network, physics and player authority

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 286 | Adapt | Keep transport separate from server identity and session policy. Match mode, generations, schemas and lock before admission. Only verified identities satisfy online claims. Direct connect is independent of discovery. | [Network and authority](../runtime.md#network-and-authority) |
| 288 | Keep | Guests require both game and host permission. Verify listing identity, endpoint, lock and expiry separately. Never silently downgrade a verified session. Issue fresh scoped guest generations. | [Hosting and community](../packages.md#hosting-and-community) |
| 290 | Keep | Test no-Steam public guest, stricter server, stale listing, duplicate names and moderation. Restore suspended optional dependents on leave, cancel and crash. Respect mandatory user blocks. | [Updates and join](../packages.md#updates-and-join) |
| 294 | Keep | Reserve ordered acknowledged control traffic and bounded retries for admission, policy, reset and disconnect. | [Network and authority](../runtime.md#network-and-authority) |
| 295 | Keep | Sequence and timestamp input. Recheck scope, actor, target, range and rate. Ignore duplicates and expiry. | [Network and authority](../runtime.md#network-and-authority) |
| 296 | Keep | Replicate approved component fields per audience and acknowledged baseline. Bound quantization error. Separate removal, relevance loss and replacement. | [Network and authority](../runtime.md#network-and-authority) |
| 297 | Keep | Restore constraints, contacts, trigger membership and proxies in an isolated correction space. Replay unacknowledged inputs. Suspend prediction and request a new baseline when history or dependencies are missing. | [Network and authority](../runtime.md#network-and-authority) |
| 298 | Keep | Bound transient effects and voice. Reevaluate recipients. Expire obsolete frames before they starve control traffic. | [Network and authority](../runtime.md#network-and-authority) |
| 299 | Keep | Reserve control capacity independently of content delivery quotas, progress and cancellation. | [Network and authority](../runtime.md#network-and-authority) |
| 301 | Keep | Include tools, animation, cells, ownership and joints in the joining baseline. Cancel obsolete fragments on visibility changes. Replace overrun history. Test deletion and recreation mid-join. | [Network and authority](../runtime.md#network-and-authority) |
| 303 | Keep | Separate player, connection, character and seat. Release control and leases on exit. Replace the connection generation on reconnect. Verify late input and disconnect events from the old connection have no effect. Keep durable state separate from scoped, expiring notices with bounded queues, order and reliability classes. Drop queued private notices on audience change. Never replay past effects on join. Keep server facts independent of menus. | [Network and authority](../runtime.md#network-and-authority) · [Correction and reconnect checks](../runtime.md#correction-and-reconnect-checks) |
| 305 | Keep | Keep per-entity, per-recipient acknowledgments, baseline watermarks, priority aging and idle acknowledgments. Test early confirmation before predicted creation, resync, delayed removal, join reset and repeated reconnects without duplicate effects, orphans or ID collision. | [Network and authority](../runtime.md#network-and-authority) |
| 307 | Keep | Define one correction owner and the complete dependency set per contract. Record connected mechanics, flags, steps, seeds, commands and job delivery. Suspend incomplete prediction. Test duplicates, late acknowledgments, role change and lost baselines with one confirmed effect. | [Network and authority](../runtime.md#network-and-authority) |
| 309 | Keep | Compare the same tick and acknowledged input frontier. Recreate relative moving-platform transforms, overlaps, generations, events and random streams in isolation. Interpolate remote players. Predict owned vehicles only with all dependencies. No extra live impulse. | [Network and authority](../runtime.md#network-and-authority) |
| 311 | Keep | Match prospective spawn by session, sequence, ability and ordinal. Let the server resolve hits from bounded history. Cover rejected, duplicate and expired shots, streaming, re-entry and platforms for every language. | [Network and authority](../runtime.md#network-and-authority) |
| 313 | Keep | A naive 3,200 × 128 × 20 × 60 equals 491,520,000 payload bytes/s before overhead. Compare pacing, masks, reuse and quantization at equal fidelity. This is sizing arithmetic. | [Performance method](../acceptance.md#performance-method) |
| 315 | Keep | Reserve full edit and inverse. Never copy rights with a blueprint. Check shared targets, contested grab, revocation during paste, driver loss, restored weld and join during duplication. | [From movement to construction](../runtime.md#from-movement-to-construction) |

### T317 · Listen-host succession

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 319 | Keep | Before transfer check eligibility, reachable capacity, exact lock, storage, current consent and each record. Required nontransferable state precludes migration. No restricted artifacts through normal player connection. | [Hosting and community](../packages.md#hosting-and-community) |
| 321 | Keep | Use durable membership, authority term, host, tick and journal frontier. Require exclusive authority on every publication and admission. A directory heartbeat or timeout cannot appoint a successor. | [Network and authority](../runtime.md#network-and-authority) |
| 323 | Keep | Test isolated old host in three members, undecidable pair and self-hosted coordination. Pause when exclusivity is unknown. Peer votes cannot release private records. | [Network and authority](../runtime.md#network-and-authority) |
| 325 | Keep | Transfer only eligible session state including cells, physics, ownership, history, random streams, timers, receipts and acknowledgments. Keep credentials, personal settings and operator powers local. | [Network and authority](../runtime.md#network-and-authority) |
| 327 | Keep | Preserve server and session IDs, players, bans, rights, undo ownership and operator assignment. Rotate endpoint, term and connection generations. Refresh listings and expire stale invites. Notify the SDK only after verified takeover. Never substitute a personal profile or activate a pending update. | [Network and authority](../runtime.md#network-and-authority) · [Hosting and community](../packages.md#hosting-and-community) |
| 331 | Keep | Close and save only after publication. Reopen a matching pair or report incomplete checkpoint. | [Hosting and community](../packages.md#hosting-and-community) |
| 332 | Keep | Catch up through the final tick, close the prior writer and commit one transfer. Lose confirmation after publication. Both hosts consult the durable term before writing. Only the recorded winner resumes. Require proof of noncommit before the prior writer continues. | [Hosting and community](../packages.md#hosting-and-community) |
| 333 | Keep | Ensure durable state and receipts survive separately before protected acknowledgment. Resume once, reacquire rights, issue new baselines and allow cancellation. | [Hosting and community](../packages.md#hosting-and-community) |
| 334 | Keep | Continuously verify standby, alternate connection and ordered input. No pause, menu, manual reconnect, skipped input or duplicate cue may count as seamless. | [Hosting and community](../packages.md#hosting-and-community) |
| 336 | Keep | Predeclare session, device, link, failure and workload profiles. Compare uninterrupted and interrupted grabs, welds, transfers and saves. Track ticks, worst input gap, frames, misses, correction size, audio, recovery time, bandwidth, standby cost and every failure. Preserve lock and acknowledged history. | [Network and authority](../runtime.md#network-and-authority) |

## T338 · 7 · Native services exposed to creators

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 342 | Keep | Export minimal typed pose fields. Removing a sensor disables only automatic alarms. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 343 | Keep | Separate casts and motors from gameplay rules. One driver per contested seat and one damage event after correction. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 344 | Keep | Budget 2D and 3D Landmass queries, sensing and behavior per agent and batch. Wasm supplies tasks and conditions for behavior trees and state machines. Remove the target mid-query. Cancel once, exit once, ignore late results and compare restored declared state, including blackboard values, with continuous play. | [World services](../runtime.md#world-services) · [Character navigation](../runtime.md#character-navigation) |
| 345 | Keep | Replicate weather conditions independently of particles and fog. Compare different client frame cadences. | [World services](../runtime.md#world-services) |
| 346 | Keep | Replace full menu and behavior through both layout paths. Preserve single input ownership, exit, mute and report through modals and guest failure. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 347 | Keep | Expose rebinding and capture with visible key conflicts. Deduplicate sound after corrections. | [World services](../runtime.md#world-services) |
| 348 | Keep | Cancel voice and captions on team exit. Mute applies across eligible channels. | [Hosting and community](../packages.md#hosting-and-community) |
| 349 | Keep | Offline English speech requires consent, indicators, revocation, missing-model and device-loss tests. Share only approved final intents. Track model rights and quality per language. | [Hosting and community](../packages.md#hosting-and-community) |
| 351 | Adapt | Inventory every editor route, lazy and empty views, accessibility, focus and owner. Verify IME, monitors, keyboard, clipboard, reader and protected actions. Require clean creation, Git, extension, export and publishing trials. | [Creator workflows](../editor.md#creator-workflows) |
| 353 | Keep | Recheck queued admin rights and idempotent receipts. Separate reports and sanctions by audience. Directory expires independently. Recheck changes on service return without auto-submitting private reports. | [Hosting and community](../packages.md#hosting-and-community) |

## T355 · 8 · Integration order and release evidence

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 357 | Adapt | Use N, R and S as trace IDs only. Advance an owning feature on matched evidence. No timeline or deployment follows. | [Delivery order](../README.md#delivery-order) |

### T359 · First executable proof

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 361 | Adapt | Freeze WRECKSHOP pins, fixtures and recovery point. Capture native Vulkan on Windows before rendering changes. Retire the old child-tree repair prerequisite. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 362 | Keep | Run the exact parent and child pose, cycle, detach, replacement, fresh epoch and balanced teardown test without disk or renderer. Compare event order across worker counts. | [Before the first session](../runtime.md#before-the-first-session) |
| 363 | Keep | Verify unchanged scalar bytes, named errors, state, cleanup and peer progress first. Missing adapter evidence remains per-language. | [Keep the existing movement ABI](../runtime.md#keep-the-existing-movement-abi) |
| 364 | Adapt | Generate the smallest genuine read and write. Verify one effect across real builds, distinct denial, expiry, loss and recovery. Separate handoff overhead from guest exchange and inspect installed dependencies. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) · [Binding acceptance](../abi.md#binding-acceptance) |

### T366 · Wasm acceptance sequence

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 370 | Keep | Keep one coherent input set of catalog, headers, binding generator, runtime, payload and receipts. No mixed or stale profiles. | [Evidence rules](../acceptance.md#evidence-rules) |
| 371 | Keep | Reproduce all masks, bounds, bad final group, checkpoint, healthy peers and Luau intent. Compare widths 1, 4 and 16 when supported. A missing independent managed verifier cannot pass. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 372 | Adapt | Extend the dashboard to eleven guests with matching headless, interactive and GPU inputs. Check reset, contacts, skips, four views and managed diagnostics. Do not reuse historical body counts as evidence. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 373 | Keep | Measure cold, cached, first, additional and sixteen touched owners. Park fourteen only where valid. Include wake, recovery, transfer and clean deployment costs. No automatic long run. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 374 | Keep | Before external package support require containment, parsing, compilation, multiple independent authors, version changes, lawful sharing, fault isolation and scale. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 376 | Keep | Compare exact accepted sets, preserve prior inputs and rerun affected short checks. Never depend on another working checkout. | [Evidence rules](../acceptance.md#evidence-rules) |

### T378 · Integrated sequence

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 382 | Adapt | Replace child revision and registry repairs with current dependency provenance, native target manifests, fixture discovery and renderer inventory. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 383 | Adapt | Headless lifecycle and world first. Keep native template, editor startup and Windows Vulkan baselines separately visible. | [Before the first session](../runtime.md#before-the-first-session) |
| 384 | Adapt | Prove one allowed and one denied action in each guest. Qualify cancellation, supervision, compilers and the selected sherpa-onnx speech path independently. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) · [Offline speech](../packages.md#offline-speech) |
| 385 | Adapt | Use native documents and assets, local package and cell lifetime, recovery and a distinct editor tool boundary. Include cold and warm paths without Steam. | [Delivery order](../README.md#delivery-order) |
| 386 | Keep | Begin Workshop after local support. Recheck packaged UI and listing continuity only on approved test listings. No upload authority. | [Distribution](../packages.md#distribution) |
| 387 | Adapt | Movement precedes full construction and succession. Measure actual capacity and explain misses separately from protocol correctness. | [Performance method](../acceptance.md#performance-method) |
| 388 | Keep | Verify cross-game reuse, recovery, editor SDK, Git, WESL, moderated communications, AI cancellation, merging and authority transfer. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 389 | Adapt | Require comparable pipeline evidence before retirement. Retest installed artifacts, service independence, tooling, Workshop and operations. Record the three performance decisions under current targets. | [Release decisions](../acceptance.md#release-decisions) |
| 391 | Keep | Bind each verdict to source, build, fixture, lock, hardware, trace, settings, invariant, observations, costs and unresolved cases. Include old-to-new mapping. Exit code alone cannot close a case. | [Evidence rules](../acceptance.md#evidence-rules) |
| 393 | Keep | Short matching trials first. Repeat corrected cases and dependencies. Reserve longer tests for deliberate full publication prep. Labels disclose limits. | [Evidence rules](../acceptance.md#evidence-rules) |

## T395 · 9 · Can someone build a game with just the SDK?

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 397 | Keep | Package each task with a one-page guide, contracts, initial state, trace, rights, expected events and a refused variation. Generate C++, managed C# and Luau first, then all remaining SDKs. Preserve server-only operations in every binding. | [Creator exercises](../acceptance.md#creator-exercises) · [Binding acceptance](../abi.md#binding-acceptance) |
| 401 | Keep | C01 exposes damage power in the Inspector. Count one hit per entry, ignore sustained and duplicate contacts and require the target contract and send rights. | [Creator exercises](../acceptance.md#creator-exercises) |
| 402 | Keep | C02 owner clamps armor and health. Compare six modifier orders, reject invalid numbers and unauthorized writes, deliver one death. | [Creator exercises](../acceptance.md#creator-exercises) |
| 403 | Keep | C03 move and jump on moving support. Keep jump-pad send rights narrower than input reads or motor writes. | [Creator exercises](../acceptance.md#creator-exercises) |
| 404 | Keep | C04 persist two elapsed seconds of five through restore. New character retains player. Reject revoked and duplicate timers and implied teleport rights. | [Creator exercises](../acceptance.md#creator-exercises) |
| 405 | Keep | C05 two players touch one item in the same tick. Consume it and credit one inventory atomically. Retry a lost reply without a second grant. Rejected credit leaves the item intact. | [Creator exercises](../acceptance.md#creator-exercises) · [Saves and services](../packages.md#saves-and-services) |
| 406 | Keep | C06 owned door, E and rebound keyboard/controller prompt. Recheck delayed obstruction, grant and incarnation. Modal consumes interaction. | [Creator exercises](../acceptance.md#creator-exercises) |
| 407 | Keep | C07 verify attachment and aim scope. Predict cue only, refuse client hit history and suppress duplicate or denied damage. | [Creator exercises](../acceptance.md#creator-exercises) |
| 408 | Keep | C08 combines Landmass routes with native sensing and creator behavior. Separate self health, target read and attachment scopes. Cancel a lost path, target or grant once. | [Creator exercises](../acceptance.md#creator-exercises) · [Character navigation](../runtime.md#character-navigation) |
| 409 | Keep | C09 count active, reserved and dormant wolves against the quota of five before replacing any. Racing spawners, prefab refusal, save/load and cell reactivation must never double the population. | [Creator exercises](../acceptance.md#creator-exercises) |
| 410 | Keep | C10 restored health panel reflects the permitted field after late join without duplicate subscriptions, private leaks or restore rights. | [Creator exercises](../acceptance.md#creator-exercises) |
| 411 | Keep | C11 persist, replicate and display an addon field only to its audience. Disable and restore the addon with its data. Settings changes, profile import and cache clears must neither delete durable records nor expose another player’s state. | [Creator exercises](../acceptance.md#creator-exercises) · [Profiles and storage](../packages.md#profiles-and-storage) |
| 413 | Keep | Check registration and missing grants before running packaged preview, launcher, independent and dedicated clients. Test game and standalone addon forms. Record confusing diagnostics. Reject mock-only evidence. | [Creator exercises](../acceptance.md#creator-exercises) |
| 415 | Keep | Connect typed events to existing Wasm door, pickup, cue and spawn actions using data with side, order, repeat, delay and cancellation. The standard loader resolves the provider. Validate at cook and use and cap cycles. The connection is data and supplies no native rule interpreter, script or authority. Removing a required provider disables dispatch for that interaction and identifies the broken link. Restore it and verify one dispatch. | [Creator workflows](../editor.md#creator-workflows) |
| 417 | Trial | Time first success and warm iteration including compiler setup, schema change and failed reload. Trial 50 components, theme switching, 5,000 assets, 10,000 objects and reimport during editing. | [Creator workflows](../editor.md#creator-workflows) |

## T419 · 10 · Development tools, authoring and Git

### T421 · Trusted C++ editor extensions

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 423 | Adapt | Replace creator in-process native tools with locally enabled Wasm authoring tools. Compile the external C++ SDK exercise to Wasm through common bindings. Preserve full editor workflows without gameplay or clone dependencies on installed tools. | [Creator workflows](../editor.md#creator-workflows) |
| 427 | Adapt | The native editor host owns commands, panels, inspectors, selections, diagnostics and undoable gizmos. Wasm tools request bounded authoring operations. They cannot authorize packages, register engine plugins or add runtime services or imports. | [Creator workflows](../editor.md#creator-workflows) |
| 428 | Adapt | Tools produce ordinary authored data, assets and namespaced components through scoped document operations. No native callbacks, editor memory, raw Bevy objects or custom runtime loaders cross the Wasm boundary. | [Creator workflows](../editor.md#creator-workflows) |
| 429 | Adapt | Use fresh stock processes for qualified play and validation. Keep debug control development-only. Inherit no creator-tool state or authoring grants into gameplay. | [Creator workflows](../editor.md#creator-workflows) |
| 430 | Adapt | Player and gameplay profiles exclude the authoring SDK, tool activation, Git, mutable host imports and editor enabling flags. Reject native creator libraries. Keep approved private host dependencies and WESL assets distinct. | [Who owns what](../runtime.md#who-owns-what) |
| 432 | Adapt | Retire the native creator-tool trust mechanism. Explicit approval grants only declared Wasm authoring operations. Prove containment, resource limits and denied ambient access; a signature alone grants nothing. Keep parser inputs isolated and exports independently validated. | [Creator workflows](../editor.md#creator-workflows) |
| 434 | Adapt | Distinguish disabled, missing, incompatible, changed and blocked Wasm editor tools. Record authoring SDK range, exact closure and requested grants. Exclude the editor-tool tree from gameplay scans and installs. | [Creator workflows](../editor.md#creator-workflows) |
| 436 | Adapt | Explicitly import a folder or archive and inspect inert metadata under bounds. Reject links, aliases, escapes, undeclared contents, native creator payloads and hooks. Build source to Wasm only on a separate author action. | [Creator workflows](../editor.md#creator-workflows) |
| 438 | Adapt | Show origin, publisher evidence, license, SDK range, exact tool and dependency digests, and requested authoring scope. Bind local enablement to user, project and verified closure outside gameplay. Recheck identity at load; changed dependencies or broader grants require new approval. | [Creator workflows](../editor.md#creator-workflows) |
| 439 | Adapt | Use a distinct versioned authoring SDK over the common Wasm exchange and language bindings. C++ compiles to Wasm. Specify values, lifetime, cancellation, thread affinity, errors, document tokens and undoable transactions. Host-owned trust prompts remain protected. | [Creator workflows](../editor.md#creator-workflows) |
| 440 | Adapt | Disable stops new work, revokes authoring grants, cancels pending work and releases subscriptions and document tokens. Discard stale results and recover unsaved edits with tools off. Qualify worker teardown and safe reopen. Untrusted projects execute no tools, hooks, builds or project commands. | [Creator workflows](../editor.md#creator-workflows) |
| 441 | Adapt | Use stock templates and schemas in clean tool-free exports. Check transitive contents and imports. Reject creator native payloads, authoring operations and tool runtime dependencies in gameplay. Revalidate packages and assets independently. Keep signing separate with trusted final confirmation. | [Creator workflows](../editor.md#creator-workflows) |
| 442 | Adapt | Compare public operation IDs, signatures, permissions, headers, manifests and gameplay behavior before and after a Wasm editor tool. Authored data may change. New host capabilities require a reviewed platform and SDK release, never a creator plugin. | [Creator workflows](../editor.md#creator-workflows) |
| 444 | Adapt | Transfer a Wasm tool folder and archive to a second machine. Test command, inspector, dock, nested edit, undo, unsaved recovery, disable and safe reopen. Refuse changed closure, incompatible SDK, missing grants, native payloads and self-approval. Inspect actual loaded modules and installed files. Verify tool-free exports and stock play; player builds expose no authoring operations. | [Creator workflows](../editor.md#creator-workflows) |

### T446 · Document editing

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 448 | Keep | Cycle overlapping selections, edit groups, adjust pivots, snap, bookmark and undo reparent. Restore by ID. Apply play results only explicitly. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 449 | Keep | Clean and contextual prefab editing, variants, unpack, field and subtree apply or revert. Preview closed scenes. Keep placement, names and external links local. Resolve collisions and orphan overrides. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 450 | Keep | Index inbound links and stage recoverable multi-file edits as one undo. Detect concurrent changes, failed saves and removed inherited fields. Distinguish every history owner. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 451 | Keep | Trace defaults, inheritance, events, modifiers, correction and edits. Show unknown cause and suggested fix without leaking private state, paths or symbols. | [Creator workflows](../editor.md#creator-workflows) |
| 452 | Keep | Support external editing, completion, typed diagnostics and optional breakpoints. Compile samples against the packaged SDK. Keep untrusted project inspection inert. | [Creator workflows](../editor.md#creator-workflows) |

### T454 · Integrated Git

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 456 | Keep | Include stage and unstage, stash restore, remote management, changelists and cache exclusions. Merge stable-ID fields three ways preserving order. Resolve conflicting fields, deletes, ambiguous moves and binaries explicitly. Validate before writing. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 458 | Keep | Only trusted first-party integration operates a verified Git client. Inert project open includes no status, hooks or filters. Honor ownership checks, external approval and OS credential storage. | [Creator workflows](../editor.md#creator-workflows) |
| 460 | Keep | Protect open work, show losses and retain recovery before changes. Report divergence, missing Git, LFS and locking. No automatic rewrite, forced push or silent conversion. | [Creator workflows](../editor.md#creator-workflows) |
| 462 | Keep | Two workstations merge independent edits and resolve same-field conflicts. Verify rename links, discard recovery, dirty switch cancel, lost remote and binary restore. Exclude agent and hosted PR assumptions. | [Creator workflows](../editor.md#creator-workflows) |

## T464 · 11 · Detailed behavior behind the retained services

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 466 | Keep | Use detailed cases to define behavior. Keep experiments independent of actual launch criteria. | [What governs this plan](../README.md#what-governs-this-plan) |

### T468 · Player-facing behavior

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 472 | Keep | Map actions per player and show current bindings. Route once through protected controls, modal, tool and world. Test unplug, remapping, composition, focus loss, drag, unpause and stuck input. | [World services](../runtime.md#world-services) |
| 473 | Keep | Choose one first-person, third-person or temporary camera per view by priority and stable tie. Pick from the displayed frame and check cut, collision, moving target, resize, covered private object and server-side intent. | [World services](../runtime.md#world-services) |
| 474 | Keep | Show binding, target and availability. Match press, hold, cancel and release to one action. Recheck reach, sight, generation, tool and authority on server. | [World services](../runtime.md#world-services) |
| 475 | Keep | Preserve transitions, blends, masks, IK, attachments and one motion writer. Derive windows from server ticks. Join on clip state and test interrupted blends, skipped frames and ragdoll transitions. | [World services](../runtime.md#world-services) |
| 476 | Keep | Bound voices, queues and buffers. Support spatial buses, priority, ducking, occlusion and streaming. Test device loss, mute and cell cancellation without stalling gameplay. | [World services](../runtime.md#world-services) |
| 477 | Keep | Track tile versions, dynamic obstacles, links, radius, partial paths and filtered senses. Budget replans and fixed-clock task transitions. Prevent obsolete results reviving abandoned actions. | [World services](../runtime.md#world-services) · [Character navigation](../runtime.md#character-navigation) |
| 478 | Keep | Profile batched transforms, casts, vectors, noise, meshes, sorting, codecs and spatial work. Expose stable order, costs and errors. Leave game-specific reward policy in packages. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |

### T480 · UI and text

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 482 | Keep | Preserve keyed focus, scroll and edits across virtualization and reorder. Batch changes under limits. One widget model supports both layout paths and temporary overlays. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 483 | Keep | Test installed narration against visible names, state and focus with the backend enabled. A disabled backend cannot qualify. Check directional ties, nested modal return, keyboard alternatives, controller focus, contrast, noncolor cues, reduced motion, plurals, RTL and mixed scripts, composition, graphemes, long clusters, soft hyphens, missing glyphs and clipboard limits. Preserve text across displays and scaling. Offer dock commands without dragging. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) · [Accessible first session](../editor.md#accessible-first-session) |
| 484 | Keep | Compare screen, directly drawn and texture-backed panels using one display list. Hit-test the shown frame with clipping, depth, visibility, transforms and owner. Cancel capture on occlusion, destruction or lost authority. Recheck actions on the server. Labels must never reveal hidden actors. Keep platform prompts and moderation above creator surfaces. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) · [Visual quality](../editor.md#visual-quality) |
| 485 | Trial | Trial 100,000 virtual rows and 300 moving labels during reorder, language change, resize and restore. Measure latency, shaping, draws, retained state and release. | [Visual quality](../editor.md#visual-quality) |

### T487 · Renderer and physics checks

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 489 | Keep | Record nonempty frame identity, transforms, input, camera, pipeline, driver and output. Compare geometry, colors, UI hits and motion. Exercise resize, device loss, warmup and final-reader retirement. | [Visual quality](../editor.md#visual-quality) |
| 491 | Adapt | Validate LOD, instances, texture intent, residency, sampling and variants. Bound pipeline warmup. Separate SDR, AgX, HDR, shadow, geometry and ray trials. No silent substitute for required effects. | [Visual quality](../editor.md#visual-quality) |
| 493 | Adapt | Compare a rotating support and sleeping stack against uninterrupted collision response after restore. Check shapes, layers, casts, sensors, impacts, joints, motors and gravity. Measure connected island waits, work stealing and teardown. Cosmetic effects cannot decide hits, cover or navigation. | [From movement to construction](../runtime.md#from-movement-to-construction) · [One authoritative tick](../runtime.md#one-authoritative-tick) |

### T495 · Later workloads retained from v26

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 497 | Defer | Compare cell sizes, safe arrival, stalls, memory, bytes and recook. Preserve IDs, exclusion masks and hand edits through terrain, scattering, cave, wind, road, river, bridge and spline regeneration. | [Later experiments](../audit.md#later-experiments) |
| 498 | Defer | Test movement, swimming, driving, enemies, pickups, teams, markers, permissions, cooldown, chat, weather and return in the large sample. Keep 5,000 and 500,000 static-piece trials separate from the live yard. | [Later experiments](../audit.md#later-experiments) |
| 499 | Defer | Require named budgets for advanced destruction, articulation, SDF, fluids, retargeting, lip sync and cinematics. No replacement renderer, upscaling or CUDA prerequisite. | [Later experiments](../audit.md#later-experiments) |

## T501 · 12 · Compatibility, diagnostics and delivery checks

### T503 · Qualification matrix

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 507 | Adapt | Record actual native OS, CPU features, GPU, driver, backend, display and memory. Verify both sides of proposed minima. Separate reference and headless evidence. Qualify Windows and Linux first, Apple silicon and mobile under the required follow-up gates. | [Products and systems](../README.md#products-and-systems) |
| 508 | Keep | Pin project editor, SDK, formats and templates. Support side-by-side offline repair, affected-project preview and explicit upgrade. Removing a recent shortcut cannot delete work. | [Creator workflows](../editor.md#creator-workflows) |
| 509 | Keep | Publish versioned diffs and replacements. Dry-run on copies preserving unknown optional data. Check interrupted and repeated migration, old supported binaries and paired recovery. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 510 | Keep | Audit immutable dependencies, provenance and clean installation. Reject unintended files, machine paths, stale generated data, missing notices and mismatched templates. Cross-packaging requires native target checks. | [Release decisions](../acceptance.md#release-decisions) |
| 511 | Keep | Change a texture and compare actual changed files, chunks and bytes. Test interrupted transfer, full disk, corrupted cache, stale cohort and repair. Preserve immutable live sessions. | [Release decisions](../acceptance.md#release-decisions) |
| 512 | Adapt | Review first-party and upstream notices per artifact, including fonts, models, ports and tools. No implicit rights from library licenses. Guest source optional, creator shader source required. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 514 | Keep | Require stable ranges, unchanged last supported binaries, earliest promised migrations and idempotent interrupted recovery across supported products and languages. Keep major compatibility. Exclude USD and speculative effects. | [Release and compatibility](../acceptance.md#release-and-compatibility) |

### T516 · Diagnostics and support

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 518 | Keep | Provide deterministic headless and expected-error cases, scoped console settings and bounded debug geometry. A deliberately broken fixture must fail. Omit privileged access in normal clients. | [Evidence rules](../acceptance.md#evidence-rules) |
| 519 | Adapt | Correlate ticks with jobs, Rapier, guests, buffers, graphics, UI, networking and commits. Check repeated teardown and diagnose without stalling or leaking private data. | [Evidence rules](../acceptance.md#evidence-rules) |
| 520 | Keep | Local bounded crash reports, exact symbols and explicit unresolved frames. Review redactions before optional sharing. No automatic uploads, path activation or private payload collection. | [Evidence rules](../acceptance.md#evidence-rules) |
| 521 | Keep | Generate docs from actual supported schemas. Verify clean creator, Git, operator and recovery journeys. Align packaged help, site, redirects, search, examples and notices. | [Creator workflows](../editor.md#creator-workflows) |
| 522 | Keep | Keep stable public names. Record ownership, consumers, rollback, fixtures and retirement criteria. Check failure paths, races, lifetimes and packaging. Never count skipped inputs. | [Evidence rules](../acceptance.md#evidence-rules) |

## Source formatting

Each original heading carries its line number above. The following physical lines complete the count. Table headings supply column names to their associated decisions.

**Table headings (18)**
15, 37, 75, 107, 131, 162, 173, 218, 265, 292, 329, 340, 368, 380, 399, 425, 470, 505.

**Table dividers (18)**
16, 38, 76, 108, 132, 163, 174, 219, 266, 293, 330, 341, 369, 381, 400, 426, 471, 506.

**Code fences (4)**
84, 87, 196, 204.

**Empty lines (174)**
2, 4, 6, 8, 10, 12, 14, 24, 26, 28, 30, 32, 34, 36, 44, 46, 48, 50, 52, 54, 56, 58,
60, 62, 68, 70, 72, 74, 81, 83, 88, 90, 92, 94, 96, 98, 100, 104, 106, 112, 114, 116, 118, 120,
122, 124, 126, 128, 130, 139, 141, 143, 145, 147, 149, 151, 153, 155, 157, 159, 161, 170, 172, 179, 181, 183,
185, 187, 189, 191, 193, 195, 205, 207, 209, 211, 213, 215, 217, 229, 231, 233, 235, 242, 244, 246, 248, 254,
256, 258, 260, 262, 264, 273, 275, 277, 279, 281, 283, 285, 287, 289, 291, 300, 302, 304, 306, 308, 310, 312,
314, 316, 318, 320, 322, 324, 326, 328, 335, 337, 339, 350, 352, 354, 356, 358, 360, 365, 367, 375, 377, 379,
390, 392, 394, 396, 398, 412, 414, 416, 418, 420, 422, 424, 431, 433, 435, 437, 443, 445, 447, 453, 455, 457,
459, 461, 463, 465, 467, 469, 479, 481, 486, 488, 490, 492, 494, 496, 500, 502, 504, 513, 515, 517.
