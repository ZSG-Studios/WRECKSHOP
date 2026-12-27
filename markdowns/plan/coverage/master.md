# Master Plan review

[Review index and method](README.md) · [Plan](../README.md) · [Source record](../audit.md#source-record)

Source `EGP-Master-Plan.md` at Git blob `0821fceb275fe2ed3149243377e62b6a7c024631`. The 995 original lines include 524 content lines. Each decision below adds detail to the linked section. Headings preserve the source topic for navigation. They carry no approval of the old design.

## M1 · EGP · Custom engine, games and mods master plan

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 3 | History | Draft 11 supersedes earlier EGP drafts. Preserve the reviewed revision independently of WRECKSHOP versions. | [Source record](../audit.md#source-record) |
| 5 | Adapt | Use all six sources together. Separate product decisions, contract details, inventory and historical evidence. Old lab runs confer no current pass. | [Source record](../audit.md#source-record) |
| 7 | Adapt | Start from local pins and the live movement proof. Keep launch qualification and stable compatibility separate. | [Delivery order](../README.md#delivery-order) |
| 9 | Adapt | Use Bevy ECS, scenes and schedules with Rapier and Lightyear. Rebuild behavioral fixtures once. Exclude Godot runtime, legacy scene import and compatibility loaders. | [Native Bevy design](../core.md#native-bevy-design) |
| 11 | Adapt | Split GPUI desktop tools from Bevy game widgets and interactive surfaces. Keep equivalent code and layout paths, focus, accessibility and whole-editor tests. | [Editor modules](../editor.md#editor-modules) · [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 13 | Adapt | Use native Rust services, shared package contracts and private guest and creator-asset processing. Run creator authoring tools as Wasm with separate editor grants. Use Lightyear and local speech. | [Who owns what](../runtime.md#who-owns-what) · [Hosting and community](../packages.md#hosting-and-community) |
| 15 | Adapt | WESL ships independently of Wasm. Keep Bevy shaders and wgpu, validate creator assets separately. No Slang-only backend, alternate creator language or visual graph requirement. | [Shader assets](../editor.md#shader-assets) |
| 17 | Keep | Render normal play, previews and exports at selected pixel dimensions. Exclude dynamic undersampling, reconstruction and synthesized frames, including addon effects. | [Visual quality](../editor.md#visual-quality) |
| 19 | Keep | Use DuckDB for every role. Qualify embedded offline storage and the hosted Rust service separately. Treat Quack as a separate trial. Require durability and concurrency before release. | [One database engine](../packages.md#one-database-engine) |
| 21 | Adapt | Retain full editor, Git, tools, Steam-free play, hosting and Workshop decisions. Measure 128 builders and 144 Hz as stretch targets. Keep narrower test releases and later 1.0 distinct. | [Release decisions](../acceptance.md#release-decisions) |
| 23 | Keep | Owner choices take priority. Distinguish confirmed behavior from proposals about budgets, files, libraries and tests. | [What governs this plan](../README.md#what-governs-this-plan) |
| 25 | Retire | The Mono build, inconsistent EGP refs and missing physics recipe belong to the old registry. Check current pins, fixtures, registration and shipping inputs instead. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 27 | Keep | An external SDK user can compete with Sandbox, add or extend a tool and share it across experiences without an engine checkout. | [Core game independence](../acceptance.md#core-game-independence) |
| 29 | Adapt | Movement precedes the gate. Uninstall the alarm without disrupting sensor or hinge. Use the unchanged sensor in two other games without Sandbox. | [From movement to construction](../runtime.md#from-movement-to-construction) |

## M31 · 1 · Decisions and precedence

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 33 | Adapt | Resolve conflicts using current WRECKSHOP decisions and pinned sources. Review upstream changes individually with credit and regression evidence. No inherited operating authority. | [What governs this plan](../README.md#what-governs-this-plan) |
| 35 | Keep | Evaluate optional Bevy features first, then Rust alternatives and narrow native integration. Record comparative evidence and escalate scope changes through Voice. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 39 | Adapt | Preserve creator workflows while building Bevy features incrementally. A Godot runtime rewrite and transitional widget layer serve no purpose here. | [Native Bevy design](../core.md#native-bevy-design) |
| 40 | Adapt | Register native Rust features for one application lifecycle. Keep versioned native interfaces only where required. Exclude project-loaded native gameplay plugins. | [Who owns what](../runtime.md#who-owns-what) |
| 41 | Adapt | Rust leads live play. Cover all eleven languages with isolated Wasm and external compilers. Keep managed execution guest-only. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 42 | Keep | Role and technical permission govern one public SDK for all authors and languages. Support notices remain advisory. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 43 | Adapt | Creator-installed editor tools run as Wasm through a distinct authoring SDK over the common versioned exchange. Retain project controls, explicit local enablement and built-in Git. Exclude authoring operations from gameplay and player builds. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 44 | Adapt | Use ECS entities and scheduled Rapier systems. Rebuild owned regression scenes and keep old comparison traces outside the product. | [Native Bevy design](../core.md#native-bevy-design) |
| 45 | Keep | Keep Sandbox rules, menus, weapons, economy and modes optional. Use independent test games to prove that separation. | [Core game independence](../acceptance.md#core-game-independence) |
| 47 | Adapt | Demonstrate native startup and a real worker exchange. Planned APIs and legacy loaders establish neither. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

## M49 · 2 · Where code lives

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 53 | Adapt | Presentation reads simulated state and submits intents. Bevy owns rendering, Rapier physics and the host I/O. | [Who owns what](../runtime.md#who-owns-what) |
| 54 | Adapt | Keep game and world panels in Bevy and privileged desktop actions in GPUI. No Controls transition. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 55 | Adapt | One authority per session with platform-only storage access. Reuse ECS, scene, schedule and networking plugins. | [Native Bevy design](../core.md#native-bevy-design) |
| 56 | Adapt | Daybreak owns containment requirements for guests, parsers and shader cooks. Expose no native, path, editor or GPU handles. | [Who owns what](../runtime.md#who-owns-what) |
| 57 | Keep | Distribute bindings, schema tooling, resolver, builder and actionable diagnostics without a source checkout. Use Xmake and Cargo. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 58 | Keep | Apply equal guest budgets, imports and failure policy to official controllers, inventory, tools and UI. Keep generic queries, constraints and AI in core. | [Core game independence](../acceptance.md#core-game-independence) |
| 59 | Adapt | Experience projects own entry, scenes, rules and settings. Keep local test definitions with each package. | [Where work belongs](../README.md#where-work-belongs) |
| 61 | Adapt | Edit a document through undoable operations, project it into a viewport and qualify play in a clean production process. Keep asset import separate from project loading and tool approval. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 63 | Keep | Generate validators, language types and calls, docs, inspector metadata and tooling descriptions from versioned fields, phases, rights, units and errors. Test negotiation. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 65 | Keep | Specify alignment, encodings, ownership, diagnostics, cancellation and buffers. Exchange checked offsets and lengths, never foreign runtime objects. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

### M67 · EGP-Wasm is the required implementation guide

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 69 | Adapt | Retain EGP-Wasm as an optional comparison reference. Ship local sources and tests with no dependency on the lab. | [Moving the guest contract](../audit.md#moving-the-guest-contract) |
| 71 | Keep | Recheck changed adapters against identical valid, denied, state and peer cases. Document intentional differences and equivalent controls before promotion. | [Evidence rules](../acceptance.md#evidence-rules) |
| 75 | History | Seven private stores, 43 bodies, two 36,000-tick trials, C delivery and Vulkan views are historical Windows evidence only. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 76 | Adapt | Retain real untrimmed .NET 11 WASI and GC. Expand the eight-owner 49-body dashboard to all eleven current languages. Test finite, headless, interactive and GPU paths separately. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 77 | History | Historical runtime and private managed payload sizes and assembly counts only identify old artifacts. Recheck data, behavior, features and live cost independently. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 78 | Adapt | Rust leads live play. Qualify C++, managed C# and Luau next. Require per-language SDK, pack, compatibility and platform evidence before advertising support. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 80 | Adapt | Extend catalog with Odin, C3 and AssemblyScript. Derive builders and payloads, encapsulate offsets, share compatible compiled modules and isolate mutable owner state. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 82 | Adapt | Replace Box3D, EnTT, SDL and native comparison tools with the pinned stack. Preserve observable movement, recovery and broader public service requirements. | [Where WRECKSHOP differs](../audit.md#where-wreckshop-differs) |
| 84 | Keep | Publish stable views. Defer notification commands, bound chains and preserve actor, package lineage and generation through jobs and timers. | [One authoritative tick](../runtime.md#one-authoritative-tick) |

## M86 · 3 · The package is the unit of reuse

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 88 | Adapt | One playable entry. Lock shared data plus per-side and target artifacts, separate runtime and payload identities and optional source maps. Shader-only content can omit Wasm. | [One package model](../packages.md#one-package-model) |
| 90 | Keep | Keep identity independent of provider, subscription and path. Use one resolver for local, mirrored and Workshop releases without requiring Steam. | [One package model](../packages.md#one-package-model) |
| 92 | Keep | Select one playable experience root and compatible mode, then enable individual addons in the profile. Explain incompatibility. Downloading alone never launches content. Keep editor tools separate. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 94 | Adapt | Separate development outputs from installed per-package releases, staging, scratch and durable records. Reference versioned data from profile and world indexes. Publish declared files only. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 96 | Keep | Daybreak owns storage containment across all producers. Use identity-scoped handles and public dependency exports. Refuse aliasing, links, path changes and cross-package writes. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 98 | Adapt | Ship raw WESL alongside Wasm with declared transitive inputs. Cover published assets and modules by release identity. Keep gameplay source optional and exclude producer binaries. | [Shader assets](../editor.md#shader-assets) |
| 100 | Adapt | Admit shader sources as assets without guest execution. Apply identical checks with and without gameplay. Separate device readiness from gameplay start. | [Pipeline checks](../editor.md#pipeline-checks) |
| 102 | Adapt | Keep managed per-package caches outside immutable releases. Recheck compiler, profile, inputs, device and grants. Rebuild stale entries from source and preserve failure policy. | [Pipeline checks](../editor.md#pipeline-checks) |
| 104 | Adapt | Version typed material ranges and defaults. Verify code and asset locks together. Cover six families. Group spatial materials with shadows, UI with world panels, and sky with fog. Test particles, post-processing and compute as the other three families. Test each with one asset-only pack and eleven guest language profiles for 72 base combinations per graphical target. Verify authorized resource access and bounded dispatch. | [Pipeline checks](../editor.md#pipeline-checks) |
| 106 | Keep | Extract reusable features independently of playable roots. Expose the same contract types to games and addons. Keep internals and player records private. | [One package model](../packages.md#one-package-model) |
| 110 | Keep | Deny the sensor when tagged angle reads are unavailable. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 111 | Keep | Allow a manual alarm while the optional sensor link is dormant. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 112 | Keep | Report missing build-history support for the Sandbox-specific browser in a different game. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 113 | Keep | Import racing checkpoints into one mode without loading the racing game or affecting other modes. | [Core game independence](../acceptance.md#core-game-independence) |
| 114 | Keep | Rank scoreboard replacements by resolved order. Fall back only to a declared default and preserve both possible notices. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 116 | Adapt | Begin with object, tool and prompt contracts. Add people, damage and screen contracts independently. Verify unit mappings, narrow pose access, author-owned sensor events and actual provider behavior. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 118 | Keep | Check requested rights against imports and content, declare dynamic uses explicitly and show the author a review before packing. | [One package model](../packages.md#one-package-model) |
| 121 | Adapt | Treat the alarm JSON opening as an illustrative release record. Keep editable manifests in TOML. | [One package model](../packages.md#one-package-model) |
| 122 | Keep | Identify the alarm by a stable publisher-scoped package ID. | [One package model](../packages.md#one-package-model) |
| 123 | Keep | Assign an immutable alarm release version. | [One package model](../packages.md#one-package-model) |
| 124 | Keep | Negotiate its gameplay contract version independently of release version. | [One package model](../packages.md#one-package-model) |
| 125 | Keep | The prompt interface is required for manual activation. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 126 | Keep | Scope the base interaction to the alarm's own object. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 127 | Keep | Separate optional parts from required functionality. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 128 | Keep | The sensor integration is its own selectable part. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 129 | Keep | Bind the compatible sensor event version for that part only. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 130 | Keep | Request threshold listening separately from prompt interaction. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 131 | Keep | Close sensor scope without moving its grant to the root. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 132 | Keep | Resolve the set of enabled parts into the profile. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 133 | Keep | Seal the complete manifest only after dependency and capability review. | [One package model](../packages.md#one-package-model) |
| 136 | Keep | Test a functioning manual alarm, then attach an active event provider with no alarm rebuild. A schema file alone is insufficient. | [Resolution and permissions](../packages.md#resolution-and-permissions) |

## M138 · 4 · Resolve before running

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 140 | Keep | Verify decoded files, formats, API and immutable identity before activation. Establish publisher separately from content integrity. Accept guest code only and keep compiled caches local. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 141 | Keep | One version per identity per world. Preserve exact locks. Explain cycles and unsatisfied chains. Resolve optional dependencies one way and check actual operations and rights. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 142 | Keep | Intersect host, exports, mode, server, owner and request limits at use. Distinguish omitted open policy, zero exports and closed access. Reject unknown policy and privilege amplification. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 143 | Keep | Dependencies precede owner order then stable ID. Explain inverted edges. Denial wins. Add then scale then clamp, reject empty intersections and expose every writer and winner. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 144 | Keep | Lock shared graph, options, policy and active providers separately from private authority, target artifacts and local overlays. Preserve good graph and save on staging failure. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 146 | Keep | Stage missing required releases transitively in the selected profile. Reuse eligible copies. Respect pins, policy and conflicts. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 148 | Keep | Apply the full graph atomically at a safe boundary. On failure preserve profile, order, lock and session. Report chain, version, cause and remedy. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 150 | Keep | Preview optional features individually without fetching. Opt-in starts normal dependency checks. Skipping a sensor keeps the manual alarm. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 152 | Keep | Promote explicit selections to manual even when installed automatically. Recompute remaining game, mode and addon dependencies. Preview orphaned automatic entries and block dependent removal. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 154 | Keep | Disable together at the next boundary. Leave subscriptions, files, other profiles and dormant data intact. Require exact restore or migration on a copy. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 156 | Keep | Test tool → helper → library removal. Preserve a shared or manual library while disabling the unused helper. | [Profiles and storage](../packages.md#profiles-and-storage) |

### M158 · Bulk uninstall of unused addons

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 160 | Keep | Separate user-initiated uninstall from disable. Preview source, version and removable per-item and total bytes, with confirmation and cancel. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 162 | Keep | Check inactive profiles, sessions, dependencies, locks and recovery leases twice. Preserve durable records. Report actual reclaim and skipped entries. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 164 | Keep | Exercise cancellation, use after preview, session-only and inactive-profile protection. Reinstall an eligible release and recover saved data. | [Profiles and storage](../packages.md#profiles-and-storage) |

### M166 · Profile-aware mod caches

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 168 | Keep | Within a package, share artifacts only on equal relevant inputs. Different settings, tool, dependencies, device or policy may split entries. Omit references from exports. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 170 | Keep | Drop only the selected profile's references. Reclaim after last use and rebuild lazily without changing configuration. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 172 | Keep | Support package and library scopes. Defer reclamation until readers and GPU work finish. Prevent stale writers republishing invalidated data. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 174 | Keep | Two profiles share one artifact and diverge on another. Clear each scope and verify reuse, rebuilding, isolation and durable data. | [Profiles and storage](../packages.md#profiles-and-storage) |

### M176 · Saved and shareable mod profiles

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 178 | Keep | Keep configuration, last activation and candidate separate per game and profile. Serialize edits by revision, assign unique generations and preserve server authority over shared choices. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 180 | Keep | Retain twenty committed revisions plus a separately protected last successful activation when older. Include imports, follows and updates. Count an in-window working revision once. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 182 | Keep | Track time, cause, manual status, releases, providers, order, settings versions, policy and pins by reference. Protect retained records from trimming and keep private history local. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 184 | Keep | Preview undo or exact restore. Revalidate availability, authority and current policy, using eligible mirrors only. On refusal name the blocked release and offer other complete revisions. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 186 | Keep | Apply restore as another undoable revision. Fork followed profiles and keep save history separate. Verify any required matching world before switching. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 188 | Keep | Test restart after order and setting edits, missing or revoked pins and twenty-plus unsuccessful candidates. Move the working marker only on success and leave other profiles untouched. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 190 | Keep | Use separate durable settings per package and profile. Apply defaults for missing fields, never previous values. Keep temporary server overrides separate. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 192 | Keep | Switch two profiles through restart, all cache clear scopes and a server override. Check original values and relevant-input sharing. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 194 | Keep | Export an allowlisted portable lock, selections, statuses, order, providers, shareable settings and update rules. Omit grants, history, secrets, paths, saves and private locks. Import inactive with own access, local issue policy and exact versions. Snapshots do not pin future updates. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 196 | Keep | Workshop collections carry the portable configuration and references. Exclude private payloads and access rights. | [Distribution](../packages.md#distribution) |
| 198 | Keep | Either import choice creates an inactive profile from the selected revision. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 200 | Keep | Followers stage creator changes with visible membership, order, provider and setting differences. Revalidate before switching. Preserve working and live versions on failure. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 201 | Keep | Independent copies ignore later creator changes even if the collection remains installed. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 203 | Keep | Warn on the first saved local edit to a follower. Offer a separate copy or cancellation. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 205 | Keep | Give the copy a new ID, its own settings, update rules and pins. Keep pending revisions on the original. No fork on cancel, failure, no-op or automatic package updates. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 207 | Keep | Compare a copy against the latest validated original by membership, provider, order, settings, updates and pins. Preview selections and dependencies. Preserve unselected edits. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 209 | Keep | Revalidate the whole merged copy. Save selected changes together on that copy only. Cancellation or failed validation changes neither profile. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 211 | Keep | Following controls configuration independently of package updates. Retain manual choices and pins. Copies can update their addons. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 213 | Keep | On another installation test subscribe without activation, import both ways, pending revision, cancel and save fork, restart, selectively import one setting, preserve custom order and pins, reject invalid partial merges and check future updates. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 215 | Keep | Persist operator assignment independently of revisions and forks. Start the first world explicitly. Missing assignment, dependencies or matching state puts an existing server in maintenance. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 217 | Keep | Default automatic package updates on for local, imported, shared and server profiles. Only the controlling owner changes the default. Preserve it through restarts and snapshots. | [Updates and join](../packages.md#updates-and-join) |
| 219 | Keep | Store per-addon overrides and exact holds with each profile including export and import. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 223 | Keep | An unspecified update choice follows the current profile switch. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 224 | Keep | An explicit automatic choice can stage even when the profile default is off. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 225 | Keep | Hold across automatic updates. A manual selection changes the held version while preserving hold mode. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 227 | Keep | Shared choices follow the operator only. Import cannot activate or unpin. | [Updates and join](../packages.md#updates-and-join) |
| 229 | Keep | Verified issues warn by default. Optional blocking holds affected changes and dependents only. Preserve mandatory refusal under either choice. | [Hosting and community](../packages.md#hosting-and-community) |
| 231 | Keep | Separate pin conflicts from manual holds. Retain eligible releases, display versions, pin, affected chain and linked issue and allow reporting without unpinning. | [Updates and join](../packages.md#updates-and-join) |
| 233 | Keep | Solve independent updates against retained versions. Recheck shared dependencies and complete candidate. Reevaluate holds after fixes or policy changes. Use recovery for revoked active sets. | [Updates and join](../packages.md#updates-and-join) |
| 235 | Keep | Recheck origin, permissions, order, notices and providers on each candidate. Show new required dependencies, hold new privileges for consent and restart a stale solve after edits. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 237 | Keep | Disabled automatic updates or holds invalidate stale candidates. Validate manual changes too. A blocked locked release must fail visibly without substitution. | [Updates and join](../packages.md#updates-and-join) |
| 239 | Keep | Stage against an unchanged running lock, save and advertised revision. No forced restart, live swap or schedule. Reevaluate at restart against the final checkpoint. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 241 | Keep | Test both defaults × all three overrides, portable exact import then update, two restarts, missing dependency, lost grants, reassignment, policy reversal after staging, manual and resumed updates and revoked locked releases. | [Activation and recovery](../packages.md#activation-and-recovery) |

### M243 · Configurable load order for conflicting replacements

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 245 | Keep | Apply technical limits first. Local order affects permitted local slots only. All clients follow the operator's shared order. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 247 | Keep | Preview last eligible winner on reorder. Suppress losing handlers only for the contested slot. Preserve eligible unrelated features. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 249 | Keep | Name competing addons, feature, owner and winner before activation and join. Recompute on change. Show conflict and support notices independently. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 251 | Keep | Reverse local and shared orders separately. Count one action per slot. Prohibited or dependency-breaking orders cannot win. | [Resolution and permissions](../packages.md#resolution-and-permissions) |

### M253 · Addons outside the developer’s supported configuration

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 255 | Keep | Permit technically eligible unsupported choices. Preserve hard limits for missing contracts, capabilities, authority, server policy and protected surfaces. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 257 | Keep | Before enable, autojoin or rejoin show a protected impact notice with affected game, mode and addon. Retain status in details until recomputed. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 259 | Keep | Compare the same HUD under supported, allowed but unsupported and prohibited configurations, including restart. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 261 | Keep | Explain disabled features using the precise version mismatch, dependency chain, remaining working behavior and smallest available remedy. | [Resolution and permissions](../packages.md#resolution-and-permissions) |

## M263 · 5 · Hosting, failure and recovery

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 265 | Keep | Enforce the same server authority for solo, listen and dedicated. Recheck actor, range, rate, generation, quota and rights on delayed work. Missing actor fails player-only actions. | [Network and authority](../runtime.md#network-and-authority) |
| 266 | Keep | Match target lock, shared digests and policy. Explain optional dependent suspensions before temporary overlay. Block mandatory conflicts. Restore preferences after leave, refusal or crash. Resync late joiners and ignore stale replies. | [Updates and join](../packages.md#updates-and-join) |
| 267 | Keep | One production loader supports the launcher and independent exports with menu and updater. Keep offline local use, optional Steam and automatic permitted sync without extra listing or approval. | [Distribution](../packages.md#distribution) |
| 268 | Keep | Daybreak owns isolation of guests, asset workers and compiler jobs. No ambient access, web or in-process fallback. Budget guest, host, expanded data, entities, queues and traffic per owner and world. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 269 | Adapt | Cook WESL only from approved inputs in isolated work. Platform controls options and writes. Reject publisher binaries and tools. Apply the same policy throughout preview, cook and installation. | [Pipeline checks](../editor.md#pipeline-checks) |
| 270 | Keep | Check final interface and device limits for individual and combined work. Bind only authorized resources. Separate GPU cost, developer support and gameplay grants. | [Pipeline checks](../editor.md#pipeline-checks) |
| 271 | Keep | Block required failures and preserve the working revision. Identify package, shader, device and failed check. Report residual driver risk and limits of timing a submitted job. | [Pipeline checks](../editor.md#pipeline-checks) |
| 272 | Keep | Only small asynchronous results from approved owned outputs. Enforce source disclosure and aggregate limits. Cancel on owner, grant or world change. GPU output cannot establish authority. | [Pipeline checks](../editor.md#pipeline-checks) |
| 273 | Keep | Allow technically permitted game effects and visibility overrides with appropriate notices. Preserve native dimensions. Protect platform overlays outside creator passes and never extend hidden-state access. | [Visual quality](../editor.md#visual-quality) |
| 274 | Keep | Reject all pending effects on failure. Restore from trusted records or pause dependents. Missing guards deny. Apply bans, narrower rules and withdrawn consent immediately within declared ceilings. | [Required fault evidence](../runtime.md#required-fault-evidence) |
| 275 | Keep | Retain world, graph, stable IDs and dormant package records. Restore exact dependencies or make an explicitly resolved copy. Stage migrations without live effects. Check interruptions and reactivation. | [Saves and services](../packages.md#saves-and-services) |
| 276 | Keep | Preview-only reload drains and swaps a checked dependency group at a tick. Renew handles and subscriptions, preserve stale good preview on failure, restart incompatible or mixed cohorts. Exclude from exports. | [Creator workflows](../editor.md#creator-workflows) |

### M278 · Joining and updating a live community

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 280 | Keep | Menu compares advertised immutable revision with verified installations and fetches allowed missing dependencies. Caches and server requests cannot establish eligibility. | [Updates and join](../packages.md#updates-and-join) |
| 281 | Keep | Stage and validate graph, content, expansion and permissions. Preserve previous set. Resolve again at menu on last-minute revision change. | [Updates and join](../packages.md#updates-and-join) |
| 282 | Keep | Persist restart intent before draining, block succession, checkpoint and restart affected processes. Distinguish first join, local change and shared update. Keep unrelated sessions intact. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 283 | Keep | At maintenance revalidate assignment and settings. Migrate the final checkpoint, prove startup and publish the matching pair before admission. Allow cancel through wait. Fresh reconnect only, with publication-aware recovery and no stale retry. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 284 | Keep | Stay at menu on incomplete client updates. Recover only an eligible matching pair on server, else stay in maintenance. Suppress restart loops. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 286 | Keep | Preserve writes acknowledged after activation. Recover the generation or prove lossless reverse migration and replay. Otherwise keep both histories and halt. Immediately stop revoked dependencies without substituting a live release. | [Activation and recovery](../packages.md#activation-and-recovery) |

## M288 · 6 · Build order and acceptance

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 290 | Adapt | Design local and Workshop ingestion together. Deliver offline first, Workshop before public launch and reuse early after movement. | [Delivery order](../README.md#delivery-order) |
| 294 | Adapt | Start headless Bevy and ABI v2 with Rust, then C++, C# and Luau. Measure IPC, memory, startup, batch cost and error mapping. Missing platform evidence keeps that language open. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 295 | Keep | Offline local game and separate tool install, transitive enable, cook, save, update and restart. Shuffle discovery order, reject inconsistent packages and check cleanup. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 296 | Keep | Publish and update three Workshop types without duplicate listings. Browse in game. Subscribe without enabling, resolve required graph, skip then choose a recommendation, test missing, pinned and denied requirements. | [Distribution and operations](../acceptance.md#distribution-and-operations) |
| 297 | Adapt | Exercise two builders, authorized undo, reopen, late join, headless and public API parity. Start capacity measurement early. Let blank mode supply every provider. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 298 | Keep | Run the same sensor on three independent mechanisms without sensor-specific game code. Verify optional alarm removal, unchanged Sandbox and vehicle-course race and checkpoints, closed-experience refusal, precision tools and vehicles. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 299 | Keep | Reverse two armor modifiers, then all six three-language orders. Repeat rejection 1,000 times alongside a healthy player. Exercise timers, missing entries, exhaustion and failed migration. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 300 | Keep | Interrupt empty-cache sync, revise midway, prove new process identities and restored save. Cancel separately during download and startup. Cover standalone offline, hosting, guest policy and editor-only reload. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 301 | Adapt | Create a configurable addon and map from the installed SDK. Auto-sync a second machine with and without tools and compare exports on Windows and Linux for launch. Repeat on Apple silicon for its follow-up. Verify mobile consumer parity separately. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) · [Products and systems](../README.md#products-and-systems) |
| 303 | Adapt | Match revisions, inputs, states, costs and execution paths for empty, single and mixed owners. Report limits, reserve long runs for qualification and leave 256 exploratory. | [Evidence rules](../acceptance.md#evidence-rules) |
| 305 | Keep | Separate version axes. Publish introduction through removal, replacements and migration errors. Promote after two independent consumers and network use. Test unchanged previous-minor and later stable same-major guests. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 307 | Keep | Require launch evidence before public release. Stable 1.0 adds cross-version upgrade, interruption, retry, compatibility reports and acknowledged state. Exclude OpenUSD and legacy effects. | [Release decisions](../acceptance.md#release-decisions) |

## M309 · 7 · Product decisions

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 311 | Adapt | Keep open defaults, physics creation, launcher and independent exports, allowed sync, persistent update options and full-restart activation. Scope live reload to editor preview. | [Product goals carried forward](../README.md#product-goals-carried-forward) |
| 313 | Keep | Reproduce every official mode with the SDK. Include reusable frameworks, Wasm Luau, allowed sync, cancellable same-server rejoin, community operations and English speech. | [Product goals carried forward](../README.md#product-goals-carried-forward) |
| 315 | Keep | Independent C++ tool, C# sensor and Luau alarm interoperate. Swap the sensor without consumer edits in both delivery modes. Share identity and eligible packages only. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 317 | Keep | Track median, tails, peaks, activation, join and traffic. Predeclare extra budgets from independent baselines. Include refusals, containment and recovery. Avoid unmatched comparisons. | [Performance method](../acceptance.md#performance-method) |
| 319 | Keep | Offline, free Workshop content and private sharing first. Optional registries and direct tool sharing need no second listing. Defer marketplace and paid distribution. | [Distribution](../packages.md#distribution) |

## M321 · 8 · What a creator can build

### M323 · Replace the game loop

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 325 | Keep | Declare five optional slots. Inactive providers contribute no input, background tasks, handlers or UI. Root owns lifecycle. Platform retains exit and recovery. | [Core game independence](../acceptance.md#core-game-independence) |
| 327 | Keep | Blank free-camera mode replaces all five providers. Test grid spawn, vehicle controls, lap timing, standings, finish and return to building via restart. | [Make the separation testable](../core.md#make-the-separation-testable) |

### M329 · Three ways to share work

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 333 | Keep | A pinned library ships in its consumer's guest. Report transitive provenance, licenses and permission changes. No automatic downloaded build hooks. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 334 | Keep | A separate service owns rights, state and budget. Require typed requests, responses, timeouts, cancellation and graceful optional loss. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 335 | Keep | Resolve moved cooked assets by stable ID after repacking. Reject scripts and dangling references in content-only packages. | [One package model](../packages.md#one-package-model) |
| 337 | Keep | Use serialized service contracts across languages. Upgrade one linked consumer while another stays pinned. Swap services without recompiling consumers. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |

### M339 · Generated EGP access

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 341 | Adapt | Review each Bevy operation, return and callback for realm, phase, rights, affinity, lifetime and cost. Expose no arbitrary reflection, raw ECS or UI access. Upstream methods never become guest rights automatically. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 345 | Keep | Spawn, select and delete a tagged prop. Check transform, camera and lifetime access and reject the retired handle. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 346 | Keep | Use ray and shape queries, forces, grabs, welds and hinges in one authoritative gate graph. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 347 | Keep | Close a focused tool panel, release capture and restore rebound actions without firing. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 348 | Keep | Play one spatial sound through a bounded volume group after a corrected prediction. | [World services](../runtime.md#world-services) |
| 349 | Keep | Restore clip, blend and gate pose on late join without replaying old markers. | [World services](../runtime.md#world-services) |
| 350 | Keep | Cancel sensing, Landmass avoidance and path work on stream-out. Drop stale completion and make one authoritative behavior transition. | [World services](../runtime.md#world-services) · [Character navigation](../runtime.md#character-navigation) |
| 351 | Keep | Use standalone and combined shader packs, bounded dispatch and readback. Reject undeclared inputs and foreign data. | [Pipeline checks](../editor.md#pipeline-checks) |
| 352 | Keep | Recover a committed write despite lost acknowledgement. Deny access to a different game's record. | [Saves and services](../packages.md#saves-and-services) |
| 354 | Keep | Require second use case for new primitives and per-language and target positive, refused and expired-handle coverage. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |

## M356 · 9 · Multiplayer that creators opt into

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 358 | Keep | Make replication, prediction and rollback independent opt-ins. Estimate traffic and history, reject incompatible schemas before spawn, bound correction, reset on role change or exhausted history. | [Network and authority](../runtime.md#network-and-authority) |
| 360 | Keep | Declare guest and succession policy via SDK with typed readiness and term changes. The host alone verifies identity, consent and authority. | [Hosting and community](../packages.md#hosting-and-community) |
| 362 | Keep | Baseline gate IDs, owners, endpoints and constraints before deltas. Scope undo to its owner. | [Network and authority](../runtime.md#network-and-authority) |
| 363 | Keep | Predict movement and grab targets first. Server decides grabs. Evaluate shared-body prediction separately from interpolation. | [Network and authority](../runtime.md#network-and-authority) |
| 364 | Keep | Reconcile opted-in state in isolation. Replay ordered unacknowledged input, deduplicate effects, confirm rewards and saves, query historical shapes and resync on gaps. | [Network and authority](../runtime.md#network-and-authority) |
| 365 | Keep | Two clients contend, a third arrives late. Impair delivery and reconnect. Check privacy, convergence, bounded history and one undo or sound. Report first cross-platform divergence. | [Network and authority](../runtime.md#network-and-authority) |

## M367 · 10 · Creator workflow and persistent content

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 369 | Adapt | One profile launches an isolated server and several previews. Reproduce via CLI with role, player, package and tick in traces. | [Creator workflows](../editor.md#creator-workflows) |
| 371 | Adapt | Deliver editor-only command, panel, inspector, gizmo, import and diagnostic tooling as Wasm. Compile the C++ compatibility exercise to Wasm through common bindings. No runtime ABI extension. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 373 | Adapt | Offer Create, Install, Enable and Disable for Wasm authoring tools via a separate local folder or archive. Show exact closure and editor grants, require fresh project/build approval and provide tools-off recovery. | [Creator workflows](../editor.md#creator-workflows) |
| 375 | Adapt | Retire creator native editor privileges. Approve scoped Wasm authoring operations locally, separate from profiles, joins and subscriptions. Verify clean exports in stock applications. | [Creator workflows](../editor.md#creator-workflows) |
| 377 | Adapt | Support manual online sharing of Wasm authoring tools. Defer commerce and integrated tool store. A gameplay listing or download grants no local enablement or authoring rights. | [Distribution](../packages.md#distribution) |
| 379 | Keep | Test built-in Git across workstations including stable-ID diffs, conflicts and recovery. Keep undo separate. Hosting optional. Opening an untrusted project must not run Git. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 381 | Keep | Share template, contract selection, isolated previews, empty and compatible tests, immutable build, review and publishing manifest across GUI and CLI. | [Creator workflows](../editor.md#creator-workflows) |
| 383 | Keep | Validate existing listing rights, type-specific entry checks and local parity. Preview version, target, contents, notes and fixes. Require explicit publish or update. | [Distribution](../packages.md#distribution) |
| 385 | Keep | Retain listing and package ID across immutable releases. A failed update never creates an alternate listing. Offline workflow remains available. | [Distribution](../packages.md#distribution) |
| 387 | Keep | Persist operation and item, reconcile ambiguous callbacks and required agreements, verify availability before announcements or fixes. Exclude credentials and private server components. | [Distribution](../packages.md#distribution) |
| 389 | Adapt | Provide blank, Sandbox, guest tool, library, service and content templates with tests and public boundaries. Scaffold Wasm editor tools separately through the common binding path. | [Creator workflows](../editor.md#creator-workflows) |
| 390 | Keep | Inspect owner, package, provider, pending commands, audience, refusal and cost. Use source mappings when available and exclude private symbols by default. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 391 | Adapt | Release assets independently with WESL, stable references, target variants, separate gameplay identity and bounded import. Test missing, oversized, unsupported and editor-only inputs in a clean consumer. | [First import](../editor.md#first-import) |
| 392 | Adapt | Code and layout data use the same checked Bevy widgets. Verify modal input, world coordinates, server action validation and independently accessible protected controls. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 393 | Keep | Scope durable writes by owner, game, package, record and version. Include profile for settings. Require quotas, retries, owner export and recovery through crash, return and provider absence. | [Saves and services](../packages.md#saves-and-services) |

### M395 · Publisher and operator responsibilities

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 397 | Keep | Match release identity and dependencies across providers. Separate discovery from use, protect publisher namespaces and keep local blocks effective on mirrors. | [Distribution](../packages.md#distribution) |
| 399 | Keep | Operators rehearse and pin eligible pairs. Publisher withdrawal, delisting, server denial and mandatory revocation have separate effects. Keep credentials out of client manifests. | [Hosting and community](../packages.md#hosting-and-community) |

## M401 · 11 · Playing, hosting and operating communities

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 405 | Keep | Offline solo installs, saves, restarts and resumes without providers or network. | [Distribution](../packages.md#distribution) |
| 406 | Keep | Exercise LAN discovery and direct endpoints independently from directory and enforce verified-only admission where selected. | [Hosting and community](../packages.md#hosting-and-community) |
| 407 | Keep | Test four listen modes, abrupt loss mid-operation, absent successor and former host return. | [Hosting and community](../packages.md#hosting-and-community) |
| 408 | Adapt | Deliver headless configuration, persistent assignments, world profiles, backups, logs and supervised recovery on Windows and Linux at launch and on Apple silicon macOS in the required follow-up. | [Products and systems](../README.md#products-and-systems) |
| 410 | Keep | Provide public directory, browser, favorites, invites and direct connect with requirements and access mode. Recheck independent endpoint freshness and player eligibility. Test full, expired, removed and offline cases. | [Hosting and community](../packages.md#hosting-and-community) |
| 412 | Keep | Browse all four Workshop types in game. Show compatibility, dependencies and progress. Require explicit play, mode selection, enablement or collection import after subscription. | [Distribution](../packages.md#distribution) |
| 414 | Keep | Subscription is library-only. Explicit profile enable obtains the complete required graph together after policy and compatibility checks. | [Distribution](../packages.md#distribution) |
| 416 | Keep | Collection download, preview, follow or copy each leave existing profiles and sessions unchanged. Activate separately. | [Distribution](../packages.md#distribution) |
| 418 | Keep | Use Steamworks for Workshop access subject to sign-in, entitlement and service availability. | [Distribution](../packages.md#distribution) |
| 420 | Keep | Keep locally verifiable play, LAN and direct routes usable during outages. Suspend only dependent functions. Explain unverified requirements, enforce current rules and recheck on return. | [Hosting and community](../packages.md#hosting-and-community) |
| 422 | Keep | Steam first for verified profiles. Keep offline, LAN and scoped guests distinct. Games allow public guests and servers may narrow. Recheck labeled policy. No name-based inheritance or fallback on failed verification. | [Hosting and community](../packages.md#hosting-and-community) |
| 424 | Keep | Authorize each moderation operation and record actor, reason, scope, expiry and result. Separate private reports from addon issues. Recheck bans and demotion, expiry and mirror cases. | [Hosting and community](../packages.md#hosting-and-community) |
| 426 | Keep | Protect social visibility, invitations and presence. No private addresses or reusable credentials. Cover favorites, collections, relay loss, blocked friends, private sessions, expired invites and provider reconnect. | [Hosting and community](../packages.md#hosting-and-community) |
| 428 | Keep | Route moderated channels by current audience and rate. Suppress late, muted or blocked audio, captions and synthesis. Test loss, device removal and consent changes. Keep microphone and private text inaccessible to addons. | [Hosting and community](../packages.md#hosting-and-community) |
| 430 | Keep | Match local CLI and limited remote admin semantics. Recheck queued authority. Exclude shell, raw SQL and unrestricted file operations. Exercise retries, demotion, backup recovery and offline control. | [Hosting and community](../packages.md#hosting-and-community) |

### M432 · When a listen host leaves

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 434 | Keep | Mode chooses policies and eligible successors. Owner can narrow. Disclose limits and recheck successor consent and transferable data per record before takeover. | [Hosting and community](../packages.md#hosting-and-community) |
| 438 | Keep | Save and close drains admissions and checkpoints. Crash reopening uses committed state. | [Hosting and community](../packages.md#hosting-and-community) |
| 439 | Keep | Transfer only at a committed tick. A failed departure retains current authority and offers retry or closure. | [Hosting and community](../packages.md#hosting-and-community) |
| 440 | Keep | Recover from checkpoint and committed changes under one successor with visible progress and optional reconnect. | [Hosting and community](../packages.md#hosting-and-community) |
| 441 | Keep | Promise seamless migration only with a ready standby and uninterrupted input and effects. A visible pause counts as recovery. | [Hosting and community](../packages.md#hosting-and-community) |
| 443 | Keep | Prefer peer or self-hosted coordination. Preserve locks, policy and private boundaries. Never infer succession from elapsed time, promote unrelated rights, downgrade silently or activate staged updates. Pause contested writes. | [Hosting and community](../packages.md#hosting-and-community) |

## M445 · 12 · Network and performance qualification

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 447 | Keep | Use matched short traces by default. Rerun affected workloads first and report counts, variance and unresolved tails. | [Evidence rules](../acceptance.md#evidence-rules) |
| 449 | Keep | Restrict prolonged testing to authorized preparation of an actual public release. No inherited duration or trigger from build mode. | [Evidence rules](../acceptance.md#evidence-rules) |
| 451 | Adapt | Report separate server, ordinary and crowded client verdicts. Invalid evidence cannot substantiate a claim. Apply WRECKSHOP stretch status and leave higher ambitions exploratory. | [Release decisions](../acceptance.md#release-decisions) |
| 453 | Adapt | Begin capacity trials with the construction build. Distinguish real sessions, generators, humans and renderers. Validate generators, keep impairment tests separate and repeat as features land. | [Performance method](../acceptance.md#performance-method) |

### M455 · Required crowded yard test

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 457 | Keep | One visible shared WAN yard on eight cores and 32 GB. Concurrent spawn, drag, rotate, weld, freeze, undo and contention at 60 Hz. Track all 128 participants and full replication fan-out. | [Performance method](../acceptance.md#performance-method) |
| 459 | Keep | Verify 25 unique awake dynamic bodies per builder every step plus cross-owner joints. Replace removed work in-step. Invalidate any dip. Run load clients separately. | [Performance method](../acceptance.md#performance-method) |
| 461 | Keep | Use unrounded p99 critical elapsed work at most 0.8 × 1000/60 ms. Include required waits and exclude only intentional pacing. | [Performance method](../acceptance.md#performance-method) |
| 463 | Keep | Use nearest-rank p99 across the predeclared window. Reconcile monotonic scheduled ticks, corrections, peak stalls and all accepted work across both edges. Growing backlog invalidates the trial. | [Performance method](../acceptance.md#performance-method) |
| 465 | Keep | Overload trials must recover automatically after pressure lifts. Track every throttle. Slowing simulation, skipping work or hiding load invalidates a normal run. | [Performance method](../acceptance.md#performance-method) |
| 467 | Keep | Increase body and joint complexity on the same yard and WAN. Report highest success, first failure and observed bottleneck separately from the target. | [Performance method](../acceptance.md#performance-method) |

### M469 · Client performance and sustained frame rate

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 471 | Adapt | Use native 1440p at 144 Hz on the reference PC. Treat 400–500 FPS as exploratory. Neither is a cap or a guarantee. | [Performance method](../acceptance.md#performance-method) |
| 473 | Adapt | Require maximum settings, intended features and native output throughout both traces. Record effective options. A silent quality drop invalidates the comparison. | [Visual quality](../editor.md#visual-quality) |
| 475 | Keep | Measure ordinary play and one of the 128 builders separately on the same PC. Correlate by session, term and trace using local monotonic intervals. | [Performance method](../acceptance.md#performance-method) |
| 477 | Adapt | At least 99% of unique complete intervals per workload must fit 1000/144 ms. Include stalls. Verify GPU and presentation markers, reject gaps and empty or duplicate traces. | [Performance method](../acceptance.md#performance-method) |
| 479 | Keep | Overlap independent I/O and work. Report missed intervals, clusters and causes including synchronization. Remove avoidable waits even after meeting target. | [Performance method](../acceptance.md#performance-method) |
| 481 | Keep | Preserve timeline, stutter clusters, tail percentiles, worst delay and associated events. Separate CPU, GPU and presentation, rendered versus refreshed frames and native dimensions. | [Performance method](../acceptance.md#performance-method) |
| 483 | Keep | Replay identical camera, inputs and load above target. Compare matching maximum-quality frames and tails. Disclose visual or workload changes. | [Visual quality](../editor.md#visual-quality) |

### M485 · CPU scaling and combined load

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 487 | Keep | Evaluate completed work, correctness, input and audio deadlines alongside utilization. | [Performance method](../acceptance.md#performance-method) |
| 489 | Keep | Match 1, 2, 4 and 8 cores. Record affinity, SMT, worker and process CPU, wall time, speedup and parallel efficiency. Judge headroom on eight cores. | [Performance method](../acceptance.md#performance-method) |
| 491 | Adapt | Combine Rapier, network, streaming and checkpoints with language bursts on fixed locks. Compare isolated and combined host and graphics paths including idle and cold loads. | [Performance method](../acceptance.md#performance-method) |
| 493 | Keep | Account for tails, deadline misses, queues, I/O, input, audio, switches, contention and copies by owner. Vary completion order. Reject lost actions or divergent canonical state. | [Performance method](../acceptance.md#performance-method) |

### M495 · Shared release checks

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 499 | Keep | Compare empty with equivalent C++, C# and Luau tools. Include binding calls, copies, collection, memory and startup. | [Performance method](../acceptance.md#performance-method) |
| 500 | Keep | Compare independent structures with a connected mechanism using bodies, joints, step, frames and traffic per builder. | [Performance method](../acceptance.md#performance-method) |
| 501 | Keep | Hold work constant across many small and few large packages. Attribute memory, scheduling, queue and refusal costs. | [Performance method](../acceptance.md#performance-method) |
| 502 | Keep | Measure cold, warm, interrupted and rolled-back joins by bytes, control latency, reuse and peak disk. | [Performance method](../acceptance.md#performance-method) |
| 503 | Adapt | Daybreak reviews two-package storage isolation through interrupted builds, cache reset and update. Check owner boundaries, unchanged durable records and release digests. | [Profiles and storage](../packages.md#profiles-and-storage) |
| 504 | Keep | Replay short world cycles. Track retained handles, memory, checkpoint size, restore latency and stale state. Reserve long qualification for release. | [Evidence rules](../acceptance.md#evidence-rules) |
| 506 | Adapt | Predeclare manifest and thresholds with firmware, display, network, lock, build, preset and trace. Keep failures and uncertainty visible. Repeat only affected results on matching inputs. | [Evidence rules](../acceptance.md#evidence-rules) |

## M508 · 13 · Native engine rewrite

### M510 · Ownership and migration order

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 512 | Adapt | One scheduler per simulation. Keep old comparison builds independent and outside shipping. Exercise preview, exports and headless lifecycle. | [Native Bevy design](../core.md#native-bevy-design) |
| 516 | Adapt | Use Bevy registry, commands and queries. Compare spawn, reparent, slot reuse and restore across worker counts. | [Before the first session](../runtime.md#before-the-first-session) |
| 517 | Adapt | Reproduce checked actions and recovery across guest languages without legacy or in-process loaders. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 518 | Adapt | Undo a nested override, reopen, play and run a clean export. Keep legacy startup unsupported and trace replacement fixtures. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 519 | Adapt | Cancel streaming, unload a populated cell, restore and transition levels. Count jobs, entities and physics steps. | [World services](../runtime.md#world-services) |
| 520 | Adapt | Lightyear and Replicon replace the bespoke stack. Record sensitivity to real 128-client load after the first smaller network proof. | [Network and authority](../runtime.md#network-and-authority) |
| 521 | Adapt | Trace Sandbox startup to teardown in preview, exports and dedicated play. Require public contracts only and one authoritative world. | [Core game independence](../acceptance.md#core-game-independence) |
| 523 | Adapt | Inventory callers, formats, settings, fixtures and expected differences before switching. Promote matching binaries and data. Preserve rollback and attribution, avoid legacy release switches and automatic upstream merges. | [Evidence rules](../acceptance.md#evidence-rules) |

### M525 · ECS and scene hierarchy

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 527 | Adapt | Profile Bevy table and sparse-set storage, tags, variable data and change detection. Retire custom chunk sizing. Keep independent dirty tracking for saves and replication. | [Native Bevy design](../core.md#native-bevy-design) |
| 528 | Keep | Resolve persistent references before callbacks. Preserve explicitly unavailable optional targets and player identity across character replacement. Reject handles after epoch or slot change. | [Before the first session](../runtime.md#before-the-first-session) |
| 529 | Adapt | Validate cycles and atomic reparenting in Bevy hierarchy. Separate scene, transform and cell membership. Include world resources in save and rollback rules. | [World services](../runtime.md#world-services) |
| 530 | Adapt | Project views and batched extraction from ECS for GPU, audio and editor. Headless operation excludes UI. No legacy gameplay tree. | [Native Bevy design](../core.md#native-bevy-design) |

### M532 · Native formats and first-party fixtures

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 534 | Adapt | Stable readable scene fields, optimized cooks and cell roots retain identity. Address nested edits by instance, object, component, field and element. Show conflicts, reject recursion and prevent adjacent legacy files controlling startup. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 536 | Retire | No import or fallback execution of legacy Godot projects, scenes, scripts or snapshots. Refuse without modifying originals. | [First import](../editor.md#first-import) |
| 537 | Adapt | Reauthor behavior tests with the public SDK and native scenes. Keep obsolete generator parity explicitly retired. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 538 | Keep | Preserve ordinary asset conversion with isolated deterministic cooks. Fail publication on required conflicts with source diagnostics. | [First import](../editor.md#first-import) |
| 539 | Keep | Verify duplicate names, nested overrides, reparent, cell changes, missing and stale references, undo and clean exports. Scope migrations to supported formats. | [Authoring and tools](../editor.md#authoring-and-tools) |

### M541 · Main loop, jobs and state

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 543 | Adapt | Drive start, pause, level, catch-up and teardown through Bevy states and time while the platform handles events and rendering. | [Native Bevy design](../core.md#native-bevy-design) |
| 545 | Keep | Collect sequenced input, corrections and authorized preview edits for a specific step. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 546 | Keep | Validate handles before scheduled structural changes become visible. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 547 | Keep | Order checks, modifiers, sensing, paths and animation intent using declared system accesses. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 548 | Adapt | Step each active Rapier space exactly once. Tag isolated correction and preview work separately. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 549 | Keep | Write back poses before descendant and contact handling. Defer structural work to a legal phase. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 550 | Keep | Record committed history and publish stable views for presentation, replication and persistence. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 552 | Keep | Identify data dependencies, affinity, deadlines and visibility for each feature. Keep cheap serial work local. | [Native Bevy design](../core.md#native-bevy-design) |
| 554 | Adapt | Budget Bevy pools, physics, libraries and private workers together. Batch small work, park idle workers and measure tails before expanding concurrency. | [World services](../runtime.md#world-services) |
| 558 | Keep | Partition independent queries and encodes over stable input. Reject cycles and synchronize only where needed for authoritative commit. | [Native Bevy design](../core.md#native-bevy-design) |
| 559 | Adapt | Include Rapier concurrency in the total budget and preserve its step and post-physics order. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 560 | Keep | Prepare poses, batches and audio independently. Respect window, device, submission and playback thread ownership. No blocking I/O on those paths. | [Native Bevy design](../core.md#native-bevy-design) |
| 561 | Keep | Limit requests and bytes in flight. Stage parsing, cooking and upload work in appropriate processes, then check cancellation and generation before publication. | [World services](../runtime.md#world-services) |
| 562 | Keep | Adapt per-owner concurrency using cost and queue age. Batch IPC while serializing each store, charge requested native work and validate before commit. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 564 | Keep | Merge by phase, system, resolved provider, package, entity and sequence. Capture completion tick, expiry, random streams, pending work, slot order and time. Compare canonical logical and save hashes separately. Report platform divergence. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 566 | Keep | Timestamp responsive inputs, interpolate snapshots and carry bounded catch-up debt visibly. Keep editor, game and prediction clocks distinct. | [One authoritative tick](../runtime.md#one-authoritative-tick) |

### M568 · Approved server overload policy

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 570 | Keep | Preserve ongoing play at 60 Hz. Escalate only under sustained pressure. | [World services](../runtime.md#world-services) |
| 572 | Keep | Throttle optional cache and prefetch activity first. Protect critical loading, validation, network and durable writes. | [World services](../runtime.md#world-services) |
| 573 | Keep | Limit new costly pastes, mass spawning and joints next. Inform callers. Keep existing bodies, constraints and accepted work active. | [World services](../runtime.md#world-services) |
| 574 | Keep | Change rate last. Disclose duration and effective rate to players and operators. Preserve tick order and record for replay. | [World services](../runtime.md#world-services) |
| 576 | Keep | Restore 60 Hz, then physics capacity, then bounded background work. Log operator thresholds and transitions independently of qualification. | [World services](../runtime.md#world-services) |

### M578 · Saves, streaming and networking

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 580 | Keep | Journal durable actions before acknowledgement. Check staged snapshots with seed, versions, graph, owners, IDs, world data and pending durable work. Reapply idempotently. | [Saves and services](../packages.md#saves-and-services) |
| 582 | Keep | Activate validated cells on ticks. Pin dependencies, give cross-cell structures one owner and retire handles before jobs and frame resources. Test border reversals and persistent transitions. Restart on released graph changes. | [World services](../runtime.md#world-services) |
| 584 | Adapt | Use Lightyear transport and Replicon with explicit negotiation, classes, connection identities and disconnect reasons. Daybreak verifies configured protections before hosting. Drop parallel legacy transport. | [Network and authority](../runtime.md#network-and-authority) |
| 586 | Keep | Ordered baselines and deltas, isolated common-tick replay, speculative spawn reconciliation and interpolated remote bodies share one history owner. Refresh gaps and record input, scene and lock changes. | [Network and authority](../runtime.md#network-and-authority) |

## M588 · 14 · Physics, construction, reusable gameplay and native UI

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 590 | Adapt | Keep dynamics as world roots driven by Rapier constraints, forces or explicit teleports. Validate other poses. Reject unsupported scaling and distinguish debris from authoritative obstructions. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 594 | Keep | Record actor, touched IDs, prior state and revisions across all construction operations. Reject excessive range, ownership, quota or conflicting undo. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 595 | Keep | Serialize the selected graph, relative poses, joints and dependencies. Paste twice with fresh IDs and explicit external bindings. Save, reconnect and delete one independently. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 596 | Keep | Expose seat, motor, suspension, steering and camera contracts. Cross cells, contest a seat and revoke control on exit or disconnect. Verify immediate takeover rejects stale driver input. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 597 | Keep | Compact static parts by base and part ID. Keep dynamic entities separate. Rebuild collision, rendering and network data only for dirty blocks. Gate joining interaction on readiness. | [World services](../runtime.md#world-services) |
| 598 | Keep | Optional support and damage simulation saves bounded collapse progress. Restart mid-collapse and compare authoritative fragments with an uninterrupted run. | [World services](../runtime.md#world-services) |
| 600 | Keep | Qualify alignment, snapping, duplication, blueprints, vehicles and collaborative rights. Verify each target, revoke during drag, reject partial paste and conflicting undo. Restore rights and deduplicate requests. Treat blueprints as data. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 602 | Keep | Account bodies, contacts, joints, spawns and network costs by player, structure, owner and world. Explain limits before paste. Reserve removal and recovery capacity. Separate destruction and later scale fixtures. | [World services](../runtime.md#world-services) |
| 604 | Adapt | Use ECS tasks and Landmass agents in both 2D and multi-level 3D. Feed Rerecast surfaces to 3D agents. Expose typed blackboards and cancellable paths. Budget and trace Wasm decisions. Test abort, streaming, restore and headless use. | [World services](../runtime.md#world-services) · [Character navigation](../runtime.md#character-navigation) |
| 606 | Keep | Ship replaceable gameplay families through the public API. Supply engine primitives for constraints, blending, weather, spatial sound and rendering. Prove cross-game reuse and accessibility. Gate named launch features only. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 608 | Keep | Separate character, camera and player. Revalidate server interactions, route one input once and qualify animation, paths, audio and cell readiness. | [World services](../runtime.md#world-services) |

### M610 · One native UI framework

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 612 | Adapt | Build one Bevy inventory in code and as data. Check identical layout, authorized interactions, input and accessibility. Layout declarations can neither execute code nor grant rights. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 614 | Keep | Allow complete permitted menu, HUD and panel replacement. Deactivate old handlers, preserve platform controls and separate interactive rights from shader approval. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 616 | Adapt | GPUI CE for editor surfaces and Bevy for game widgets and 3D panels. Measure stable identity, layout, focus, incremental updates and drawing without porting another widget engine. | [Editor modules](../editor.md#editor-modules) · [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 618 | Keep | Isolate trusted prompts and input. Cancel gestures and release capture on priority change. Restore only valid focus. Guest UI remains scoped, bounded and independent of editor commands. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 622 | Keep | Filter and drag in a scrolling inventory during updates and modal changes. Preserve selection, tooltip, keyboard and controller without click-through. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 623 | Keep | Verify legibility, ray coordinates, clipping and capture on moving scaled panels. Release on removal and validate shared actions on server. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 624 | Keep | Multi-edit in docked and floating inspectors across monitors. Preserve localized text, pending edits, shortcuts, undo, focus and layout. | [Creator workflows](../editor.md#creator-workflows) |
| 626 | Trial | Match UI trials for CPU, GPU, tails, input, memory, IME and accessibility. The 5,000-visible-element rebuild under 2 ms CPU remains a trial, with no Controls baseline requirement. | [Visual quality](../editor.md#visual-quality) |
| 628 | Adapt | Inventory every editor surface including animations, shaders, Git, publishing and native panels. Require independent parity and input ownership through release. No Godot widget removal work. | [Creator workflows](../editor.md#creator-workflows) |

## M630 · 15 · Creator programming model and runtime protection

### M632 · Extension points

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 634 | Keep | Cover per-object and batched operations, typed queries and lifecycle declarations. Bind examples to IDs, rights, providers and refused results across eleven SDK exercises. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 638 | Keep | Bind the actor and check target, scope and revision before callbacks. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 639 | Keep | Decisions use read-only state. Missing or timed-out required guards deny. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 640 | Keep | Accept declared modifiers only. Reject invalid output and contradictory bounds. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 641 | Keep | Commit a complete transaction once and delay irreversible effects. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 642 | Keep | Charge observer faults to their package. Keep committed work and submit follow-up intents later. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 644 | Keep | Limit replacement to exported slots. No silent substitution or false interface claims. Run every shipping template unchanged and explain missing rights and optional providers at build and join. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |

### M646 · Host and package checks

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 648 | Adapt | Run the retained Wasm and historical failure cases on this host. Lab results remain separate. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 650 | Keep | Daybreak reviews admission, signatures, limits and explicit initialization. Require isolated bounded compilation from verified Wasm. No publisher native cache or inter-worker executable transfer. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 651 | Keep | Isolate time and random state. Require instruction and elapsed limits plus process accounting. Charge native work, allocations, waits and copies. Validate outputs and recover worker loss. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 652 | Keep | Match interpreter and payload versions. Test isolation, restart, invalid input and refusal. No native fallback for an unqualified guest. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 653 | Keep | Validate movement, rate, provenance, ownership, visibility, hits and rewards on server. Retain minimal review evidence and distinguish correction from misconduct. | [Network and authority](../runtime.md#network-and-authority) |
| 654 | Keep | Keep crash data local by default. Preview and redact submissions. Scope records, symbols, retention and deletion. Verify package privacy. | [Evidence rules](../acceptance.md#evidence-rules) |
| 656 | History | Daybreak reviews pinned Wasmtime and interpreter guidance against actual integrations. Upstream guidance cannot confer acceptance. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 658 | Keep | Repeat cross-package transactions per language with reversed replies, mid-flight revocation, service cancellation, stale incarnations and worker failure. Only complete current decisions commit. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

## M660 · 16 · Steam Workshop, package distribution and community operations

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 662 | Keep | Local first and Workshop next for four content types. Retain direct, private and offline routes. No extra public listing, paid launch, shared inventory, travel or implied launch date. | [Distribution](../packages.md#distribution) |
| 664 | Keep | WRECKSHOP owns compatibility, issue tracking, server discovery and profile semantics. Exercise collection manifests through delivery without trusting native metadata to carry settings. | [Distribution](../packages.md#distribution) |
| 666 | Keep | Store Workshop IDs as provider metadata. Historical pins need eligible local or authorized exact mirrors. No archive promise or silent substitution. Preserve last eligible profile. | [Distribution](../packages.md#distribution) |
| 668 | Keep | Match app and item callbacks, require stable complete snapshots and retry concurrent changes. Keep provider files and subscriptions outside cleanup. Dedicated servers use assigned requirements without desktop Steam. | [Distribution](../packages.md#distribution) |
| 670 | Keep | Reauthorize immutable reuse for the consuming game, app, license, target and rights. Prefer eligible bundles, isolate private data and explain missing external rights. | [Distribution](../packages.md#distribution) |
| 672 | Keep | Validate explicit publisher roles, immutable identity, side-specific payloads, data-only packs, dependencies, licenses and compatibility. Link claimed fixes to exact releases. | [Distribution](../packages.md#distribution) |
| 673 | Keep | Filter by verified type with distinct actions, compatibility, size, permissions, notes, support and optional features. Differentiate claims from tests and keep private collections out of search. | [Distribution](../packages.md#distribution) |
| 674 | Keep | Bound resumable staging. Protect active and recovery copies independently of caches. Daybreak owns permitted destination, access and quota policy. Separate public fetch from LAN and private routes. | [Distribution](../packages.md#distribution) |
| 675 | Keep | Local, LAN and direct play continue when verifiable. Explain service-specific failure. Operator moderation cannot replace platform withdrawal. | [Hosting and community](../packages.md#hosting-and-community) |
| 676 | Keep | Handle private digest-specific reports, notices, appeal by another reviewer and rejoin checks. Test identity changes, revoked releases, lost membership and mistaken withdrawal. | [Hosting and community](../packages.md#hosting-and-community) |

### M678 · Addon issue and incompatibility tracker

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 680 | Keep | Offer report from details, conflict or update. Match combinations, versions and symptoms locally. Review scoped fields, add evidence, confirm or submit separately. No automatic report. | [Hosting and community](../packages.md#hosting-and-community) |
| 682 | Keep | Count unique accounts per issue independently of observations. Merge duplicates with redirects, union of voters and preserved visibility and history. | [Hosting and community](../packages.md#hosting-and-community) |
| 684 | Keep | Give each affected maker a scoped dashboard for versions, evidence, confirmations, verification and releases. Omit inaccessible package details. | [Hosting and community](../packages.md#hosting-and-community) |
| 686 | Keep | Perform profile matching locally. Preview and redact shared fields. Preserve privacy across search, merge, dashboards and alerts. Keep logs and private state local. | [Hosting and community](../packages.md#hosting-and-community) |
| 688 | Keep | Either affected developer or authorized moderator can verify. Show matching versions, evidence link and hold state. Votes alone never trigger warnings. | [Hosting and community](../packages.md#hosting-and-community) |
| 690 | Keep | Changing to warning mode rechecks the candidate and clears only that discretionary hold. Technical blocks persist and support notices remain distinct. | [Hosting and community](../packages.md#hosting-and-community) |
| 692 | Keep | Recheck each exact profile after linked fixes or offline catch-up. Preserve pins, manual choices, restrictions and unrelated issues. Clear only resolved holds, stage eligible updates and preserve recurrence history. | [Hosting and community](../packages.md#hosting-and-community) |
| 694 | Keep | Pin Physics Tools 1.0, hold Weld 2.0, advance Paint and count two voters despite a duplicate. Test both verifiers and Weld 2.1 with manual, denied, failed and recurring variants. | [Distribution and operations](../acceptance.md#distribution-and-operations) |
| 696 | Keep | Two matching profiles both warn and update unrelated content. Only the opt-in profile holds affected updates. Recheck the fix. Revocation blocks both. | [Distribution and operations](../acceptance.md#distribution-and-operations) |
| 698 | Keep | Assign service, directory, moderation, release, signing, recovery and incident ownership before public operation. Define access, retention, cost and capacity. | [Hosting and community](../packages.md#hosting-and-community) |

## M700 · 17 · Developer tools and release gates

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 702 | Keep | Use one editor and CLI project model with local publication preview, structured corrective diagnostics and dedicated-server trace export. | [Creator workflows](../editor.md#creator-workflows) |
| 704 | Keep | Routine, internal, packaging and dry-run jobs stay short. Publication preparation requires separate intent. Tests never publish. | [Evidence rules](../acceptance.md#evidence-rules) |
| 706 | Keep | Verify each language from clean SDK to multi-client trace, refusal, correction, busy frame, map, service and second profile. Cross-check API, devices, scene, server, recovery, Git and site guides against packaged binaries. | [Creator workflows](../editor.md#creator-workflows) |
| 710 | Adapt | Establish native world, worker, bounded compiler, service and SDK checks. Track speech feasibility independently of movement. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 711 | Keep | Create, cook, save and reopen prefabs. Check reimport, unsupported inputs, cell ownership, backups, templates and deterministic offline installation. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 712 | Adapt | Run the same construction scenario across preview, dedicated and export. Record equipment, mix and actual capacity. A miss limits the performance claim. | [Performance method](../acceptance.md#performance-method) |
| 713 | Keep | Exercise unchanged reuse across games, interchangeable providers, separate libraries, complete construction and authoritative AI. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 714 | Keep | Separate save and runtime hashes. Exercise privacy, moderation, fault rejection and rollback. | [Evidence rules](../acceptance.md#evidence-rules) |
| 715 | Keep | Prove independent routes under Steam and platform outages, missing and blocked content, identity policies, suspension, cancel, listening modes and standalone play. | [Distribution and operations](../acceptance.md#distribution-and-operations) |
| 716 | Adapt | Require native dependency and retirement receipts, complete editor, tools, Git, speech, moderation, clean SDK, launcher, server, standalone, regressions and release notes on Windows and Linux at launch. Repeat for the Mac follow-up. | [Release decisions](../acceptance.md#release-decisions) |

### M718 · Full public launch decision

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 720 | Keep | Label limited builds honestly. Enforce all enabled path protections even in tests. Record pending, failed or passed with matched evidence. | [Release decisions](../acceptance.md#release-decisions) |
| 724 | Adapt | N0–N5 and R0–R6 cover current engines, full advertised catalog, public contracts and private workers. No native gameplay extension path. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 725 | Adapt | Exercise a native panel and inspector with explicit trust, untrusted clone, recovery and Git conflict. Remove tools and verify unchanged guest imports and export behavior. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 726 | Keep | Include independent Sandbox, framework fixtures, four host policies, identities, social, speech, administration, issue handling and recovery. | [Release decisions](../acceptance.md#release-decisions) |
| 727 | Keep | Test local and standalone without services, licensed reuse, listing continuity, subscription, both collection paths, missing pins, interruptions and outages. | [Distribution and operations](../acceptance.md#distribution-and-operations) |
| 728 | Adapt | Adapt S0–S6 to WESL and Bevy on Vulkan and Metal. Include complete editor, world panels and protected surfaces. | [Graphics](../acceptance.md#graphics) |
| 729 | Adapt | Report full 128-builder yard and measured limits independently. Keep exact 60 Hz and headroom test for the stretch claim. | [Performance method](../acceptance.md#performance-method) |
| 730 | Adapt | Require both independent native maximum-quality traces for a 144 Hz claim. Exclude generated frames and upscaling. Retain higher rates as exploratory. | [Performance method](../acceptance.md#performance-method) |
| 731 | Adapt | Verify provenance, redistribution, installation, upgrade and rollback on Windows and Linux at launch and each follow-up as due. Rerun affected checks. No automatic publication. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 733 | Adapt | Use Xmake and Cargo. Launch Windows and Linux with Vulkan, followed by Apple silicon with Metal. AVX2 and Vulkan 1.4 are probes. No CUDA requirement. Headless needs no GPU. Version tools, SDK and cooked formats independently. | [Products and systems](../README.md#products-and-systems) |

## M735 · 18 · How the older plans carry forward

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 737 | History | Treat chapter mapping as lineage. Earlier promises, permissions and measured results have no standing here. Preserve behavioral questions via the roadmap register. | [Source record](../audit.md#source-record) |
| 741 | Adapt | Keep a single SDK and early mod support with Bevy and Wasm Luau. | [Product goals carried forward](../README.md#product-goals-carried-forward) |
| 742 | Adapt | Use shared building, cross-game reuse and eleven everyday creator exercises as executable targets. | [Creator exercises](../acceptance.md#creator-exercises) |
| 743 | Adapt | Establish minima on actual hardware for Windows and Linux first and Apple silicon later. Keep 128 builders at 60 Hz a separately measured stretch goal. | [Products and systems](../README.md#products-and-systems) |
| 744 | Keep | Evaluate existing features before every proposed library. Pin and recheck individual updates. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 745 | Adapt | Use one Bevy hierarchy with versioned world data, saves, scenes, jobs and scheduled changes. | [Native Bevy design](../core.md#native-bevy-design) |
| 746 | Adapt | Keep private native boundaries independent of public guest records and budgets. | [Who owns what](../runtime.md#who-owns-what) |
| 747 | Adapt | Keep Bevy rendering, platform backends and native output. Exclude replacement renderers and generated frames. | [Visual quality](../editor.md#visual-quality) |
| 748 | Adapt | Use Bevy code and data widgets for play and GPUI CE for a complete editor. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 749 | Adapt | Replace Jolt with CPU-authoritative Rapier. Bound cosmetic debris and apply shader policy to effects. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 750 | Adapt | Use Lightyear for replication, prediction and correction. Qualify admission, replay and four host policies. | [Network and authority](../runtime.md#network-and-authority) |
| 751 | Adapt | Use Bevy animation and audio, ECS navigation and guest decisions. Qualify Opus independently from local English recognition and synthesis through sherpa-onnx. | [World services](../runtime.md#world-services) · [Offline speech](../packages.md#offline-speech) |
| 752 | Keep | Preserve stable identities, cook, caching, validation and streaming. Defer full USD. | [First import](../editor.md#first-import) |
| 753 | Keep | Keep compact structures, support, ownership, placement and bounded collapse. | [World services](../runtime.md#world-services) |
| 754 | Keep | Keep reusable official guests and separate Sandbox release criteria from later destruction trials. | [Core game independence](../acceptance.md#core-game-independence) |
| 755 | Adapt | Keep full authoring, built-in Git and explicitly enabled Wasm creator tools separate from gameplay. The native GPUI/Bevy host alone owns engine integration. Defer agent workflows. | [Creator workflows](../editor.md#creator-workflows) |
| 756 | Keep | Preserve open policy, coexistence, optional parts and recovery. Demonstrate interoperability before SDK release. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 757 | Keep | Plan targeted privacy, integrity, crash and diagnostic checks under appropriate owners. | [Evidence rules](../acceptance.md#evidence-rules) |
| 758 | Keep | Preserve local-first delivery, independent exports, Workshop, private and direct channels and optional registries. | [Distribution](../packages.md#distribution) |
| 759 | Adapt | Replace old schedules with WRECKSHOP stages and their observable exits. | [Delivery order](../README.md#delivery-order) |
| 760 | Defer | Start movement, yard, course and puzzle. Revisit large sample for streaming. | [Later experiments](../audit.md#later-experiments) |
| 761 | Keep | Keep reproducible fixtures and current workspace operating rules. | [Evidence rules](../acceptance.md#evidence-rules) |
| 762 | Keep | Judge toolchains, authority, memory, recovery, performance and public operations independently. | [Release decisions](../acceptance.md#release-decisions) |
| 763 | Keep | Preserve operating expectations. Choose scheduling and dependencies through comparative trials. | [What governs this plan](../README.md#what-governs-this-plan) |
| 764 | History | December 5 lineage is indirect. Recheck any recovered material on its own merits. | [Source record](../audit.md#source-record) |
| 765 | History | Keep older review history as reference and recreate relevant failures locally. | [Source record](../audit.md#source-record) |
| 766 | Keep | Track API stages, definitions, generator pins, independent expected results, deprecation and versioned migration. Regenerate disposable outputs twice from clean inputs, compare them, and retain the exact versioned SDK used for release qualification. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 768 | Defer | glTF first. No OpenUSD dependency in shipping graphs. Consider offline layered interchange only for a real multi-tool workflow and verify reference and variant round trips. | [Later experiments](../audit.md#later-experiments) |
| 770 | Defer | Separate achievements, statistics, cloud, fluids, agents and the world sample from launch. Discard legacy staffing, funding, gameplay loaders and project compatibility. No procurement or publication authority. | [Later experiments](../audit.md#later-experiments) |
| 772 | History | Carry the older UI, API and host cases through the reviewed summaries. Reject native Luau and proposals to remove it. | [Source record](../audit.md#source-record) |
| 774 | Adapt | Use current workspace pins for a headless parent, child, stale-handle and restore proof. Leave EGP revision integration and renderer replacement outside scope. | [Before the first session](../runtime.md#before-the-first-session) |

## M776 · 19 · Library decisions and replacement boundaries

See the [library decisions](../libraries.md) for implementation candidates, native alternatives and qualification. The register below retains the individual behavior and replacement criteria.

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 778 | Adapt | Record who builds a capability and which implementation must qualify. A candidate list authorizes no installation, deletion or upgrade. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |

### M780 · 19.1 · Build inside EGP

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 784 | Adapt | Use Bevy ECS directly. Compare bulk query, hierarchy, slot reuse and restore under different worker counts. | [Native Bevy design](../core.md#native-bevy-design) |
| 785 | Adapt | Use Bevy schedules with explicit visibility. Compare rendered and headless ticks for double steps and cycles. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 786 | Adapt | Round-trip stable prefab overrides and undo on the Bevy project model without a legacy scene loader. | [Authoring and tools](../editor.md#authoring-and-tools) |
| 787 | Adapt | Prove inventory, moving panel and docked Inspector across Bevy and GPUI including accessibility and trust. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 788 | Keep | Preserve save semantics above the DuckDB adapter. Interrupt a cell transfer and restore one object with correct references. | [Saves and services](../packages.md#saves-and-services) · [One database engine](../packages.md#one-database-engine) |
| 789 | Adapt | Qualify Lightyear, Replicon and Rapier correction together under impairment, join, rollback and capacity tests. | [Network and authority](../runtime.md#network-and-authority) |
| 790 | Keep | Generate consistent widths, errors, denied cases and budgets across all guest bindings. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 791 | Keep | Own manifest, deterministic resolution and restart supervision. Verify equivalent graphs and interrupted recovery on all targets. | [Resolution and permissions](../packages.md#resolution-and-permissions) |
| 792 | Keep | Core owns generic physics and transactions. Any creator can reuse them without Sandbox behavior or privileged bindings. | [Where a feature belongs](../core.md#where-a-feature-belongs) |

### M794 · 19.2 · Reuse in the current fork

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 798 | Adapt | Rust and Bevy replace private C++ engine bindings. Keep Xmake orchestration, Cargo and external guest compilers. | [Who owns what](../runtime.md#who-owns-what) |
| 799 | Adapt | Keep the authoring SDK and built-in Git out of player builds. Creator tools use scoped Wasm requests, never raw repository or engine handles. Verify repository operations and optional LFS without automatic project loading. | [Creator workflows](../editor.md#creator-workflows) |
| 800 | Adapt | Include native and isolated tasks in shared CPU accounting. Require measured scaling before changing pools or allocators. | [World services](../runtime.md#world-services) |
| 801 | Adapt | Rapier 2D and 3D retain tests for contacts, shape restoration, kinematic rotation and prediction. No Box or Jolt legacy settings path. | [From movement to construction](../runtime.md#from-movement-to-construction) |
| 802 | Adapt | Keep Bevy native renderer and one window loop. No extra allocator, upscaler or Godot shader retirement program. Verify actual WRECKSHOP shader routes. | [Visual quality](../editor.md#visual-quality) |
| 803 | Adapt | Evaluate the selected Bevy and GPUI text, font, localization, window and accessibility facilities before adding libraries. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 804 | Adapt | Use ECS-driven animation, audio and AI. Verify headless navigation and late poses. Defer alternative animation and spatial audio engines until measured gaps. | [World services](../runtime.md#world-services) |
| 805 | Adapt | Start with Bevy glTF and actual enabled codecs. Isolate parsers, account for transitive format support, notices and exclusions. Avoid duplicate loaders. | [First import](../editor.md#first-import) |
| 806 | Adapt | Use FastNoise2 with FastSIMD for batched terrain and procedural textures. Test recipe identity and seam agreement across CPUs. Qualify Glaze for typed records, queries, stable schema IDs, duplicates, bounds and round trips independently of member order. | [Platform data](../core.md#platform-data) · [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 807 | Adapt | Use Rust tests, Bevy diagnostics and a guest-aware source bridge. Keep negative controls and artifact identities. Avoid a second logger. | [Evidence rules](../acceptance.md#evidence-rules) |

### M809 · 19.3 · Adopt or qualify

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 811 | Adapt | Inventory shipping shaders, generated variants, tools and fixtures. Compare layout, pixels, compute, cold and warm runs and resource refusals. Qualify WESL tooling against its actual grammar. Retire the Slang conversion mandate. | [Pipeline checks](../editor.md#pipeline-checks) |
| 815 | Trial | Verify chosen digest implementation with known vectors and equal cooks. Preserve SHA-256 source receipts and separate identity from trust. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 816 | Trial | Try Bevy’s optional Tracy integration first. Measure overhead across simulation and worker waits. Exclude remote profiling from shipped defaults. | [Performance method](../acceptance.md#performance-method) |
| 817 | Adapt | Keep the pinned Rust Wasmtime worker, external C guest ABI and WIT as tooling only. Measure teardown, budgets and failure. Do not force the lab C API or version. | [Moving the guest contract](../audit.md#moving-the-guest-contract) |
| 818 | Adapt | Use the pinned C and C++ wasm32 tooling. Recheck actual imports, approved capabilities and equivalent outputs when comparing sysroots. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 819 | Keep | Keep one matching .NET 11 Wasm runtime and per-owner managed payloads. Check real GC and deployment. NativeAOT and allocation-free examples are controls only. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 820 | Adapt | Use matching Luau and QuickJS guest versions. Test JavaScript and TypeScript independently with private state, failure and disposal. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 821 | Trial | Daybreak owns release signature and revocation requirements. Cover immutable manifest and artifact identities, exclude private credentials and keep execution permission separate. | [One package model](../packages.md#one-package-model) |
| 822 | Adapt | Qualify the Rust binding over one native DuckDB build for offline durability, bounded queues and restore before rollout. Test hosted and analytical workloads independently. | [One database engine](../packages.md#one-database-engine) |
| 823 | Adapt | Use the pinned Lightyear transport for direct and LAN. Keep optional Steam separate. Check interoperability and actual dependencies without a legacy fallback. | [Network and authority](../runtime.md#network-and-authority) |
| 824 | Keep | Qualify Steam provider interfaces, redistribution and outages. No implicit relay entitlement. Maintain locally verifiable modes. | [Distribution](../packages.md#distribution) |
| 825 | Trial | Prefer a supported Rust HTTP client for trusted callers. Test certificate policy, redirects, proxy, resume, cancellation and recovery. No guest URL surface. | [Activation and recovery](../packages.md#activation-and-recovery) |
| 826 | Adapt | Keep tracker, directory and dashboard services operationally separate while using the same database engine. Test concurrent edits, outage, recovery and cost. No compulsory second registry. | [One database engine](../packages.md#one-database-engine) · [Hosting and community](../packages.md#hosting-and-community) |
| 827 | Keep | Use sherpa-onnx for both offline recognition and synthesis. Qualify CPU inference, pack delivery and model rights separately. | [Offline speech](../packages.md#offline-speech) |
| 829 | Keep | Platform release trust is independent of addon publishing. Keep verified manual platform updates until maintained update infrastructure qualifies. Package sync has a separate decision. | [Release decisions](../acceptance.md#release-decisions) |
| 831 | Defer | Revisit lip sync, USD, math, destruction, fluids or crash libraries only against a named missing workflow. Use maintained codecs, storage, compilers and security libraries. | [Later experiments](../audit.md#later-experiments) |

### M833 · 19.4 · Source identity and blockers

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 835 | History | Draft 05 root and child refs are historical comparisons. Do not reset or combine their evidence with this workspace. | [Source record](../audit.md#source-record) |
| 839 | History | Recorded and inspected EGP engine commits differ. Use the six WRECKSHOP subtree pins and corresponding local patches for current integration. | [Source record](../audit.md#source-record) |
| 840 | History | The GDE checkout mismatch is isolated to the old extension pipeline. No WRECKSHOP GDE input. | [Source record](../audit.md#source-record) |
| 842 | Retire | The Godot version and old network guidance conflict is retired here. Update local instructions, targets and removals together. | [What was checked](../audit.md#what-was-checked) |
| 844 | History | Do not mix early Jolt, Recast, codec, GDE or transport inventories with later pins. Inspect resolved consumers rather than assuming linked features. | [What was checked](../audit.md#what-was-checked) |
| 846 | Adapt | Begin with bounded metadata and individually identified raw payloads. No automatic ZIP, PCK or arbitrary project extraction. Daybreak reviews exact linked decoders, transitive loaders and quotas before public delivery. | [One package model](../packages.md#one-package-model) |
| 848 | Keep | Track source, digest, transitive inputs, switches, licenses, notices, patches, target, owner and exit path in acquisition records. Verify offline rebuild and installed startup. Retain rollback inputs. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |

### M850 · 19.5 · What could change a choice

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 854 | Trial | Compare matched physics and streaming work. Fix ownership and oversubscription before considering a different task library. | [World services](../runtime.md#world-services) |
| 855 | Adapt | Separate transport costs from replication using matched traffic, impairment, join and recovery at the supported load. Measure 128 sessions separately as a stretch workload. No production legacy network fallback. | [Network and authority](../runtime.md#network-and-authority) |
| 856 | Keep | Run the same stateful tool per SDK and platform through refusal, preview reload, restart, memory pressure and rollback. Report the failing operation. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 857 | Adapt | Rebuild a fixture and compare transforms, collisions, saves, events and correction traces. Find the first differing phase in independent runs. | [Evidence rules](../acceptance.md#evidence-rules) |
| 858 | Keep | Cover clean direct and local sync, interrupted and expired access, revocation, offline restart, changed listings and unavailable pins. Preserve the last eligible profile. | [Updates and join](../packages.md#updates-and-join) |

## M860 · 20 · Audit of removing C# from the engine

### M862 · What changes for users and developers

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 864 | Adapt | Rust owns the platform and services. Preserve C# only in the managed Wasm guest, including editor preview. No host Mono or CLR, native gameplay shortcut or implementation-language restriction on upstream code. | [Who owns what](../runtime.md#who-owns-what) |
| 868 | Keep | Install a compatible runtime once and private payloads per addon. Verify players and operators can run offline without system .NET. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 869 | Keep | Support external managed class libraries, private references and generated types. No automatic compatibility with old nodes, arbitrary packages or native DLLs. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 870 | Keep | Prove unrelated SDK use, editing, testing and export with no .NET toolchain. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 871 | Adapt | Native editor owns managed build invocation, diagnostics, templates and reload. Do not import old managed plugins. | [Creator workflows](../editor.md#creator-workflows) |
| 872 | Adapt | Maintain native lifetimes, contract stability, diagnostics and recovery independently of legacy bindings. | [Who owns what](../runtime.md#who-owns-what) |
| 874 | Keep | Compare startup, resident memory, install size, IPC, copies, collection, tail tick and edit cost. Make no unmeasured savings claim. | [Performance method](../acceptance.md#performance-method) |

### M876 · Measured source footprint

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 878 | History | Historical file counts cover named trees only. They indicate migration scope in EGP, never WRECKSHOP deletions or build evidence. | [Source record](../audit.md#source-record) |
| 882 | Retire | The 323 engine sources and 16 managed projects have no host consumer here. Check native registration and installed dependencies. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 883 | Retire | The 29 GDE sources and seven projects are wrapper history. Replace relevant behavior checks without importing GDE. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 884 | Adapt | The 31 demo sources and project become selected gameplay exercises on public services. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 885 | Retire | Retire the old managed generator dependency. Generate guest C# from the common schema. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 886 | Adapt | Carry behaviors from the 66 managed test files and 14 projects into native or guest checks as applicable. | [Evidence rules](../acceptance.md#evidence-rules) |
| 887 | History | The historical 450 source and 39 project counts describe old trees only. | [Source record](../audit.md#source-record) |

### M889 · Specific breakpoints found in source

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 891 | Adapt | Test actual local and CI profile requirements, templates, registration and notices. Verify installed accessibility per OS. No legacy Mono graph repairs. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 892 | Adapt | Preserve project creation, language choice, help, export settings and stale-project diagnostics. The 45 Mono native files do not transfer. | [Creator workflows](../editor.md#creator-workflows) |
| 893 | Adapt | Regenerate SDK and dependency records from approved schemas independent of old csgen and prebuilt managed bindings. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 894 | Adapt | Move clock, transport, physics and prediction to single owners. Recheck sensor ordering, rotation, deletion, correction and resync without wrappers. | [Network and authority](../runtime.md#network-and-authority) |
| 895 | Adapt | Replace Signal Recovery dependencies with equivalent public guest and native fixture behavior. No Godot SDK or legacy scene startup. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 896 | Adapt | Verify bundle, export, prebuilt inventory and validation agree. Export already cooked content without compilers or host .NET packs. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 897 | Adapt | Preserve window, resize, scene, quit, project, export, physics, deterministic and multiplayer controls on the new stack. | [Evidence rules](../acceptance.md#evidence-rules) |

### M899 · Native ABI and external C# workflow

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 901 | Adapt | Native FFI boundaries declare versions, size, fixed widths, encoding, allocation ownership, affinity and cancellation. Exclude native pointers and language-specific layouts from guest data. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 902 | Adapt | Use private Rust registration. Keep negotiated guest imports and memory bounds separate from native services. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 903 | Adapt | External .NET builds yield bounded private payload, inventory, diagnostics, symbols and compiler ID. Lock the guest runtime separately. Preserve a coherent stale preview after failure. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 904 | Keep | No downloaded project builds on install or play. Only preview replaces validated instances. Preserve durable state and recheck framework and private dependencies. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

### M906 · Managed C# acceptance

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 908 | History | Trimmed .NET 10 probes distinguished unloaded, active and AOT cost. Neither idle measurements nor earlier movement and collection establish full framework parity. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 910 | Keep | Require real managed .NET 11 or newer. Measure 2 MiB incremental active commit as a trial. A miss requires optimization, never dropping GC, isolation or the language. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 912 | Trial | Compare full baseline and lazy framework loading with all assemblies retained. Recheck first-use cost, private commit, GC and feature parity. File bytes are no memory result. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 914 | Keep | Exercise classes, references, virtuals, generics, strings, collections and GC. Report exceptions, reflection, delegates, LINQ, async, serialization and memory I/O individually. Check peers and SDK-free deployments. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

### M916 · Migration gates

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 920 | Adapt | Record clean pins, ABI, discovery, isolated outputs and expected results. Reject stale or missing fixture evidence before confirming a baseline. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 921 | Adapt | Native app, editor, in-memory world and server must build and start without host-managed prerequisites. Compare CI and local outputs. Separate persistence and export checks. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 922 | Adapt | Run real managed C#, C++, Luau and all other guest entries through the public boundary. No privileged service or stub can count. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 923 | Adapt | Replace scene, network, physics and save fixtures with observable parity or documented protocol differences. Resolve divergence before closure. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 924 | Keep | Inspect binary dependencies, dynamic loading, child processes and manifests on clean systems. No host .NET packs, runtime or feed dependencies. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 925 | Retire | No managed host removal project here. Audit installed exclusions, maintain rollback, external creator SDK, examples, licenses and history. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 927 | Keep | Missing optional C# compiler prompts only when building C#. Keep unrelated languages, editing, project opening and prebuilt gameplay working. | [Creator workflows](../editor.md#creator-workflows) |

## M929 · 21 · Custom ECS networking and source reuse

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 931 | Adapt | Use Lightyear with Replicon views over Bevy ECS. No parallel replicated world, GNS rewrite or managed prediction bridge. | [Network and authority](../runtime.md#network-and-authority) |
| 935 | Adapt | Model opaque endpoints, bounded messages, delivery classes, lifecycle and disconnect diagnostics. Keep provider-specific paths separate. | [Network and authority](../runtime.md#network-and-authority) |
| 936 | Keep | Scope admission, acknowledgements, durable changes and effects to the active authority term. Transport and directory cannot nominate successors. | [Network and authority](../runtime.md#network-and-authority) |
| 937 | Keep | Map permanent identities to generation-scoped network identities. Retain tombstones and reject stale changes to replacements. | [Network and authority](../runtime.md#network-and-authority) |
| 938 | Keep | Filter per-peer fields before encoding and publish creates, changes, removals and ownership after simulation. Budget baseline recovery separately. | [Network and authority](../runtime.md#network-and-authority) |
| 939 | Keep | Maintain one correction owner. Reconcile a complete permitted set at a common tick away from live physics. Interpolate remote views. | [Network and authority](../runtime.md#network-and-authority) |
| 940 | Keep | Expose typed data and metadata only. No guest sockets, packet inspection powers or authority writes. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 942 | Keep | Replay spawn, transfer, lost baseline, reconnect, duplicate input and dropped grabs. Refuse legacy protocol. Separately test partitions, lost succession rights, competing claims and exact lock continuity. | [Network and authority](../runtime.md#network-and-authority) |

### M944 · Reference and attribution register

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 948 | History | Keep EnTT generational and sparse-set concepts as comparative notes. Verify precise MIT source and attribution before any future reuse. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 949 | History | Use LiteEntitySystem for prediction, interpolation and resync scenarios only. Any future adaptation needs exact Apache and NOTICE provenance. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 951 | Keep | Keep reference trees outside builds and installation. Record URL, revision, file, symbol, modifications, destination, review, tests and licensing for adaptations. Distinguish independent design. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 953 | Keep | Carry applicable notices and modified-source markings with actual reuse. Review mixed licenses. A hyperlink alone cannot close the release check. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |

## M955 · 22 · Database, launcher and hosted services

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 957 | Adapt | Use DuckDB across offline saves, worlds, profiles, inventories, launcher, asset indexes, profiling, analytics, reporting, hosted services, directory, issues, compatibility and dashboards. Keep separate local owners and hosted Rust services. Trial Quack with a pinned pair. No direct hosted database clients, second backend or managed service dependency. | [One database engine](../packages.md#one-database-engine) |
| 959 | Adapt | Do not infer atomicity across independent stores even when they share one engine. Use a durable publication record for multi-owner state. | [Saves and services](../packages.md#saves-and-services) · [One database engine](../packages.md#one-database-engine) |
| 961 | Keep | Stage, flush and verify immutable package generations. Publish one durable checkpoint binding profile, lock, schemas, journal position and payload references before acknowledgment. | [Saves and services](../packages.md#saves-and-services) |
| 965 | Adapt | Give each writable DuckDB file one owning process. Keep one world committer with bounded asynchronous I/O away from simulation. No project extensions or on-demand plugins. | [One database engine](../packages.md#one-database-engine) |
| 966 | Keep | Commit authoritative DuckDB inventory transfers and deduplication together. Keep game, world and owner scope and reference external immutable records. | [Saves and services](../packages.md#saves-and-services) · [One database engine](../packages.md#one-database-engine) |
| 967 | Adapt | Separate rebuildable indexes, profiling, redacted reporting and analytics from live saves in distinct DuckDB stores. Exclude private audio and membership data. | [One database engine](../packages.md#one-database-engine) |
| 968 | Adapt | Keep release references, issue links, compatibility reports, dashboards, membership and revocations behind scoped DuckDB services. Compare Quack separately. No duplicate Workshop archive. | [One database engine](../packages.md#one-database-engine) · [Hosting and community](../packages.md#hosting-and-community) |
| 969 | Adapt | Batch heartbeats and expire stale directory entries. Revalidate admission independently and preserve local routes. | [Hosting and community](../packages.md#hosting-and-community) |
| 970 | Adapt | Native Rust launcher and updater share checked delivery and manifest semantics. Qualify selected network backend, packaging and notices. | [Distribution](../packages.md#distribution) |
| 971 | Adapt | Independent community API owns dashboards, issues, compatibility and directory. No mandatory second registry. | [Hosting and community](../packages.md#hosting-and-community) |

### M973 · Storage acceptance gates

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 975 | Keep | Pin DuckDB on both launch platforms and repeat on later targets. Test offline migration, full disk, backup restore, interruption on both sides of publication, missing generations, stale writer and duplicate completion. Recover receipts exactly once. | [Saves and services](../packages.md#saves-and-services) · [One database engine](../packages.md#one-database-engine) |
| 976 | Adapt | Verify concurrent transfers and checkpoints at the declared supported load. Repeat for the 128-builder stretch workload. Record tick and commit tails, memory, queue depth, disk and recovery. No duplicates or lost work. | [Performance method](../acceptance.md#performance-method) · [One database engine](../packages.md#one-database-engine) |
| 977 | Adapt | Test concurrent hosted transactions, takeover, outages, upgrades, overload, issue links, revocation, privacy, heartbeat expiry, retry and clean restore. Single-writer evidence cannot qualify the service. Direct play survives directory loss. | [One database engine](../packages.md#one-database-engine) |
| 978 | Adapt | Set budgets before qualification. Compare identical traces with SQLite locally and PostgreSQL for hosted workloads. Keep failed service roles blocked and retest DuckDB fixes on the same inputs. Escalate measured tradeoffs through Voice before changing scope. No backend split. | [One database engine](../packages.md#one-database-engine) |

## M980 · 23 · First-release speech services

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 982 | Keep | Use sherpa-onnx for local English recognition and synthesis with offline CPU operation. Require both directions per added locale. No cloud, CUDA or headless inference dependency. | [Offline speech](../packages.md#offline-speech) |
| 984 | Keep | Consent, capture indicator and push-to-talk govern private captions. Only approved final local intents reach guest actions. Server rechecks every gameplay effect. | [Hosting and community](../packages.md#hosting-and-community) |
| 985 | Keep | Queue locale, approved voice and playback target via Bevy audio. Preserve cancel, subtitles, accessibility, mute, quotas, missing-model fallback and one playback. | [Hosting and community](../packages.md#hosting-and-community) |
| 986 | Keep | Asynchronous speech start, stop, status, cancel and completion are scoped by world, player and package. Stop on withdrawal, exit and disconnect. Keep models, mic and transcripts private. | [Public gameplay contracts](../runtime.md#public-gameplay-contracts) |
| 987 | Keep | Pin sherpa-onnx, runtime, models, vocabulary, voice data and libraries individually. Record each locale, corpus, digest, size, offline source and redistribution terms per direction. | [Offline speech](../packages.md#offline-speech) |
| 988 | Trial | Trial English streaming Zipformer and VITS models with the selected sherpa-onnx engine. Check rights, CPU, accents, false triggers, terms, overlapping audio, delay, intelligibility and cancellation. | [Offline speech](../packages.md#offline-speech) |
| 989 | Keep | Start with native interfaces, then tool selection and captions, then measured load and offline release. Test consent denial, interrupted install, missing models, cold start and inference-free servers. | [Release decisions](../acceptance.md#release-decisions) |

## M991 · Source trail

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 993 | History | Older index and v26 are secondary provenance. The reported missing Gantril file cannot be treated as a reviewed primary source. | [Source record](../audit.md#source-record) |
| 994 | History | The older draft and Mono entrypoints document then-current EGP. Use current WRECKSHOP manifests and runtime evidence for status. | [Source record](../audit.md#source-record) |
| 995 | History | Retain DarkWorks role, filtered state, world binding and delivery scenarios only. No inherited game features, backend or server-only code policy. | [Source record](../audit.md#source-record) |

## Source formatting

Each original heading carries its line number above. The following physical lines complete the count. Table headings supply column names to their associated decisions.

**Table headings (30)**
37, 51, 73, 108, 221, 292, 331, 343, 403, 436, 497, 514, 556, 592, 620, 636, 708, 722, 739, 782, 796, 813,
837, 852, 866, 880, 918, 933, 946, 963.

**Table dividers (30)**
38, 52, 74, 109, 222, 293, 332, 344, 404, 437, 498, 515, 557, 593, 621, 637, 709, 723, 740, 783, 797, 814,
838, 853, 867, 881, 919, 934, 947, 964.

**Code fences (2)**
120, 134.

**Empty lines (344)**
2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 46, 48, 50, 60,
62, 64, 66, 68, 70, 72, 79, 81, 83, 85, 87, 89, 91, 93, 95, 97, 99, 101, 103, 105, 107, 115,
117, 119, 135, 137, 139, 145, 147, 149, 151, 153, 155, 157, 159, 161, 163, 165, 167, 169, 171, 173, 175, 177,
179, 181, 183, 185, 187, 189, 191, 193, 195, 197, 199, 202, 204, 206, 208, 210, 212, 214, 216, 218, 220, 226,
228, 230, 232, 234, 236, 238, 240, 242, 244, 246, 248, 250, 252, 254, 256, 258, 260, 262, 264, 277, 279, 285,
287, 289, 291, 302, 304, 306, 308, 310, 312, 314, 316, 318, 320, 322, 324, 326, 328, 330, 336, 338, 340, 342,
353, 355, 357, 359, 361, 366, 368, 370, 372, 374, 376, 378, 380, 382, 384, 386, 388, 394, 396, 398, 400, 402,
409, 411, 413, 415, 417, 419, 421, 423, 425, 427, 429, 431, 433, 435, 442, 444, 446, 448, 450, 452, 454, 456,
458, 460, 462, 464, 466, 468, 470, 472, 474, 476, 478, 480, 482, 484, 486, 488, 490, 492, 494, 496, 505, 507,
509, 511, 513, 522, 524, 526, 531, 533, 535, 540, 542, 544, 551, 553, 555, 563, 565, 567, 569, 571, 575, 577,
579, 581, 583, 585, 587, 589, 591, 599, 601, 603, 605, 607, 609, 611, 613, 615, 617, 619, 625, 627, 629, 631,
633, 635, 643, 645, 647, 649, 655, 657, 659, 661, 663, 665, 667, 669, 671, 677, 679, 681, 683, 685, 687, 689,
691, 693, 695, 697, 699, 701, 703, 705, 707, 717, 719, 721, 732, 734, 736, 738, 767, 769, 771, 773, 775, 777,
779, 781, 793, 795, 808, 810, 812, 828, 830, 832, 834, 836, 841, 843, 845, 847, 849, 851, 859, 861, 863, 865,
873, 875, 877, 879, 888, 890, 898, 900, 905, 907, 909, 911, 913, 915, 917, 926, 928, 930, 932, 941, 943, 945,
950, 952, 954, 956, 958, 960, 962, 972, 974, 979, 981, 983, 990, 992.
