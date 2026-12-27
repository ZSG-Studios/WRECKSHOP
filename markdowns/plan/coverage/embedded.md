# Embedded Source Audit review

[Review index and method](README.md) · [Plan](../README.md) · [Source record](../audit.md#source-record)

Source `EGP-Embedded-Source-Audit.md` at Git blob `39c297209896cdc81bb0e3ee913378a25a266e22`. The 556 original lines include 338 content lines. Each decision below adds detail to the linked section. Headings preserve the source topic for navigation. They carry no approval of the old design.

## E1 · EGP · Embedded services source audit and removal plan

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 3 | History | The December 2026 Draft 11 embedded review describes EnhancedGodotProject. Treat it as a dated source audit. | [Source record](../audit.md#source-record) |
| 5 | History | Read its pipeline inventory together with the shader decisions, especially producer and device coverage. | [Source record](../audit.md#source-record) |
| 7 | History | Source inspection identifies ownership and retirement risks. Require separate evidence for behavior and no automatic deletion. | [Source record](../audit.md#source-record) |

## E9 · 1 · Decision summary

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 11 | Adapt | Build reusable trusted services as ordinary Rust and Bevy plugins. Verify startup independent of external addon loaders or extension descriptors. | [Native Bevy design](../core.md#native-bevy-design) |
| 12 | Adapt | One authoritative Bevy app owns fixed simulation, hierarchy, persistence, streaming and replication policy. Use Rapier and Lightyear. Verify callers before retiring a path. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 13 | Adapt | Inventory surviving editor, UI, diagnostics and importer callers independently. No blanket removal of shared facilities. Require complete editor surface coverage. | [Native Bevy design](../core.md#native-bevy-design) |
| 14 | Keep | Audit scanning, loading, generated code, templates, demo assets, exports and old installers. Test clean machines and upgrades from an actually used install. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 15 | Keep | Compare equal inputs, behavior, quality and hardware before claiming improvement. Treat seed, save and accessibility changes as material differences. | [Performance method](../acceptance.md#performance-method) |
| 17 | Adapt | Use WRECKSHOP formats and public APIs. Record replacement cases explicitly and reject incompatible data without a hidden importer, seed mode or script execution. | [First import](../editor.md#first-import) |
| 18 | Adapt | Run creator editor tools as Wasm with separately approved authoring grants. Keep the native Rust GPUI/Bevy host and built-in services distinct. No creator native loading or gameplay extension of public operations. | [Creator workflows](../editor.md#creator-workflows) |

## E20 · 2 · Audited inputs

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 22 | History | Interpret every original path and line against its named archival revision. Verify WRECKSHOP owners independently before implementation. | [Source record](../audit.md#source-record) |
| 26 | History | R 10aa1924 grouped project, tools and validation with unrelated local instruction and shader changes. Do not import the checkout. | [Source record](../audit.md#source-record) |
| 27 | History | Engine 65e26adf differed from recorded child 92284c38. Retain the mismatch as a comparison warning. | [Source record](../audit.md#source-record) |
| 28 | History | Extension tree 697ccc15 differed from recorded 4da6983e. No combined binary can be inferred. | [Source record](../audit.md#source-record) |
| 29 | History | LimboAI fb3ff803 was an old integration input, outside the selected Bevy stack. | [Source record](../audit.md#source-record) |
| 31 | Adapt | Freeze actual WRECKSHOP candidate, pins, patches and effective instructions together. Preserve unrelated work and exclude prior receipts from N0. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

### E33 · Later source check and drift

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 35 | History | R, E and G identify earlier source references. Separate later trees from the R0–R6 retirement checks. | [Source record](../audit.md#source-record) |
| 39 | History | R-new 476bac5d kept the older engine and GDE children. Do not treat its source lists as a matched release. | [Source record](../audit.md#source-record) |
| 40 | History | E-new b4965cd9 changed CSG, image, vendor and Mono files. Historical line evidence stays revision-specific. | [Source record](../audit.md#source-record) |
| 41 | History | G-new e1002b81 changed notice and network inputs independently of its parent. | [Source record](../audit.md#source-record) |
| 43 | Adapt | Replace the mixed gitlink repair with a coherent WRECKSHOP checkout and verified input registry. Keep N0 pending until clean integration, dependency and behavior checks. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 45 | History | Old counts were 450 C# files, 39 projects, 46, 42 and 41 module candidates by product and 47 scenes plus an AI resource. Classify those individual behaviors in the later fixture rows. None proves linked coverage. | [Source record](../audit.md#source-record) · [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 47 | Keep | Record complete source and patched input hashes in candidate receipts. Short IDs below identify historical evidence only. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 51 | Adapt | Requalify Rapier state, contact and navigation queries under matching features. Jolt cdd8a157 and Recast 9f4ce644 results cannot transfer. | [World services](../runtime.md#world-services) |
| 52 | Adapt | Replace historical Vulkan, SPIR-V, reflection and glslang pins with one qualified WESL and Bevy tool set per backend. Keep validator inputs explicit. | [Pipeline checks](../editor.md#pipeline-checks) |
| 53 | Adapt | Match actual archive, compression and texture decoder revisions, patches and linked features to review records. The old zstd, minizip and libktx declarations alone resolve no issue. | [First import](../editor.md#first-import) |
| 54 | History | LiteNetLib 9a9308eb and LiteEntitySystem 81d047aa stay historical. Different restore and running versions illustrate why active transport identity must be verified separately. | [Network and authority](../runtime.md#network-and-authority) |
| 56 | Keep | Reconcile tool acquisition, staging, locks, dependency tests and notices together at R1 and R5. Check used installations for obsolete files. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 58 | History | At f5e32ebb and b29b57a0 changes to Basis, glslang, HarfBuzz, JPEG and TinyEXR altered several expected inputs. Compare texture, text, shader and build evidence together. No integrated result transfers. | [Source record](../audit.md#source-record) |

### E60 · Selected inputs for the baseline

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 62 | History | Keep original inputs untouched and separate from current integration and release authority. No changes to archived checkouts. | [Source record](../audit.md#source-record) |
| 66 | History | f5e32ebb was the proposed old root for Xmake and inventory checks. Use current workspace inputs for actual N0. | [Source record](../audit.md#source-record) |
| 67 | History | b29b57a0 reportedly matched all 56 old receipts. This cannot qualify the Bevy stack. | [Source record](../audit.md#source-record) |
| 68 | History | e1002b81 supplied historical transport and JoltLN comparisons only. No legacy bridge is required. | [Source record](../audit.md#source-record) |
| 69 | History | b70a2196 is the old manual reference. WRECKSHOP public guides belong in documents. | [Source record](../audit.md#source-record) |
| 70 | History | 08884a14 identified the old website separately. Keep website and public guides distinct. | [Source record](../audit.md#source-record) |
| 72 | Adapt | Compare committed blob bytes, selected source, generated files, optional features and well-defined traversal with reproducible receipts. Digests alone cannot establish installed behavior or licenses. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 76 | History | Old pin 92284c38 matched 3,203 of 4,891 files and 12 of 56 receipts. Record the 1,456 changed, 232 missing, 70 extra and 30 absent selected inputs as evidence of mismatch. | [Source record](../audit.md#source-record) |
| 77 | History | Selected b29b57a0 matched 4,891 of 4,891 files and 56 of 56 receipts. This was a source comparison only. | [Source record](../audit.md#source-record) |
| 79 | History | Eight nested revisions and five GDE rows matched their representations yet could not choose the correct bridge. Require actual integration contracts. | [Source record](../audit.md#source-record) |
| 81 | Retire | No BoxLN or JoltLN bridge install. Preserve checks that source, packaged spelling, expected files and runtime lookup match. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 82 | Adapt | Preserve the 2.1.5 versus 2.1.6 transport mismatch as a stale-guide example. Verify linked Lightyear identity, pins and current guidance together. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 83 | Adapt | Require matching root, dependencies, generated files, licenses, commands, tests, installed artifacts and restore point per profile. Gaps or stale inputs block claims and later drift gets a separate comparison. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

### E85 · First integration handoff

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 87 | Keep | Capture revision, local changes, acquisition and generator inputs, dependencies and exact tools while preserving upstream history. Verify builds and linked features separately. | [Evidence rules](../acceptance.md#evidence-rules) |
| 91 | Adapt | N0 and R0 require reproducible source and output identities and representative traces. Establish independent expectations for new behavior. Defer actual Linux graphics until its hardware phase. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 92 | Adapt | N1 and 0A require clean target-specific applications and headless world startup, transaction and teardown without managed host, old generated files, creator SDK or graphics runtime for the server. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 93 | Adapt | N2 and 0B require real external guest builds, allowed imports per adapter, exact outcomes, recovery and peer progress through isolated workers on both launch systems. Separate guest parity from scene and export evidence. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 95 | Keep | Use distinct subject runs and record revision, toolchain, OS, architecture, mode, profile, commands, hashes, modules, generated and installed files, results, owner, reviewer and rollback. Preserve skips and limit long qualification. | [Evidence rules](../acceptance.md#evidence-rules) |
| 97 | Adapt | Check public guides, generated help, search, redirects, notices, release metadata and cache freshness against the same packaged APIs. Exclude outdated Mono, native addon, network and physics setup. Website publication is separate. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 99 | History | Earlier root differences concerned two inventory files and engine vendor recipes. This explains reused fixture references, without licensing reuse of old results. | [Source record](../audit.md#source-record) |

### E101 · Inventory method and limits

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 103 | Adapt | Replace the former 46, 42 and 41 candidate graph with profile-specific Cargo feature and artifact records. Require a genuine headless target independent of display switches. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 105 | History | Historical C++ term counts excluded vendors and tests and can overlap across terms. Check actual consumers before deciding equivalence. | [Source record](../audit.md#source-record) |
| 108 | History | The original SceneTree grep was a read-only source locator for 65e26adf6. Use Rust callers, registrations and actual feature graphs here. | [Source record](../audit.md#source-record) |
| 113 | Adapt | SceneTree's 84 matches pointed to mixed concerns. Use app schedules for simulation and separate editor and view logic. | [Native Bevy design](../core.md#native-bevy-design) |
| 114 | Adapt | PackedScene's 67 files motivate separate import, editing and instancing checks using stable authored references. | [First import](../editor.md#first-import) |
| 115 | Retire | Retire GDExtensionManager discovery for gameplay and creator editor tools. Its 15 historical hits justify no native creator loader. Admit editor tools as locally enabled Wasm. | [Creator workflows](../editor.md#creator-workflows) |
| 116 | Retire | GDExtension's 49 callers are historical. Use compiled platform plugins and isolated public guest contracts. | [Who owns what](../runtime.md#who-owns-what) |
| 117 | Retire | Ten GodotSharp matches indicate the old managed host path. Keep managed support inside the guest. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 118 | Adapt | The seven old FastNoiseLite references are migration examples. Use selected FastNoise2 and FastSIMD recipes, with explicit mismatch reporting. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 119 | Adapt | Preserve the abstract sampling and texture behavior represented by twelve Noise hits through the shared FastNoise2 service. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 120 | Adapt | Thirty historical JSON users span import, settings and tools. Qualify each intended Glaze consumer while retaining Bevy-owned parsing where appropriate. | [Platform data](../core.md#platform-data) |
| 121 | Adapt | Eleven HTTPClient hits do not imply guest web access. Own necessary transfers as platform services. | [Services and distribution](../libraries.md#services-and-distribution) |
| 122 | Adapt | Eight HTTPRequest uses include tools and assets. Keep approved, cancellable operations distinct from gameplay. | [Services and distribution](../libraries.md#services-and-distribution) |
| 123 | Adapt | Eight TCPServer hits included debugger roles. Separate development listeners from game networking. | [Who owns what](../runtime.md#who-owns-what) |
| 124 | Adapt | Fifteen StreamPeerTCP uses illustrate transport-independent callers. Verify each enabled service separately from gameplay sessions. | [Network and authority](../runtime.md#network-and-authority) |
| 125 | Adapt | Three ZipArchive users motivate controlled packaging and extraction trials independent of old ZIP installers. | [Services and distribution](../libraries.md#services-and-distribution) |
| 126 | Adapt | Map the 59 WorkerThreadPool references to Bevy scheduling, bounded background tasks and worker process budgets. | [Native Bevy design](../core.md#native-bevy-design) |
| 127 | Adapt | Replace AudioServer's 52 mixed uses with measured game audio, editor previews and headless exclusions. | [World services](../runtime.md#world-services) |
| 128 | Adapt | Eight Crypto references require an inventory of actual trust consumers and Daybreak review of approved integrations. | [Services and distribution](../libraries.md#services-and-distribution) |
| 129 | Adapt | Seven HashingContext references map to versioned content and integrity identities under platform ownership. | [Services and distribution](../libraries.md#services-and-distribution) |
| 130 | Adapt | Thirty-four NavigationServer3D matches span query and tooling uses. Test active navigation, bake, editor and avoidance consumers separately. | [Navigation, terrain and authoring](../libraries.md#navigation-terrain-and-authoring) |
| 131 | Adapt | Fifty-eight PhysicsServer3D matches require separation of authoritative stepping, queries and editor previews in Rapier. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 132 | Retire | Five MODULE_MONO_ENABLED references motivate package checks for accidental managed-host dependencies. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 133 | Retire | One GDExtensionInterface match does not establish a supported ABI. Use the versioned guest contract. | [Who owns what](../runtime.md#who-owns-what) |
| 135 | Keep | Verify generated registration, linked files, installed bytes and behavior independently of zero or positive source matches. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

## E137 · 3 · Engine integration seams

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 141 | Adapt | Replace old managed and external addon graphs with Xmake workspace commands over Cargo. Verify clean host configuration without guest compiler prerequisites. | [Where work belongs](../README.md#where-work-belongs) |
| 142 | Adapt | Select sources through explicit Cargo dependencies and Bevy plugin order. Check generated registration, feature flags and tests together. Do not compile one implementation twice. | [Native Bevy design](../core.md#native-bevy-design) |
| 143 | Keep | Compare each product's effective feature manifest with linked objects, actual registrations and installed files. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 144 | Retire | Drop managed-only configuration and bundle prerequisites. Fail a native host dependency on GodotSharp, hostfxr or runtime packs. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 145 | Adapt | Isolate the selected Glaze integration behind a narrow C++ build target and private Rust adapter. Check ABI layout, ownership, compiler level, exceptions, link flags and generated commands on each OS. | [Native integration](../libraries.md#native-integration) · [Platform data](../core.md#platform-data) |
| 146 | Adapt | Separate approved vendor inputs from old extension wrappers. Register native services explicitly and generate SDKs from the public schema. | [Who owns what](../runtime.md#who-owns-what) |
| 147 | Keep | Verify one registration and balanced teardown for ordinary startup, minimal tools, export, failed initialization and normal exit. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 148 | Keep | Count one step per authoritative 2D or 3D space per committed tick. Check pause, catch-up, isolated preview and correction replay. | [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 149 | Keep | Verify boot, refresh, join and world load cannot discover executable native project payloads. | [Who owns what](../runtime.md#who-owns-what) |
| 150 | Keep | Reject native descriptors during inspection, rescan, import and preview. A harmless marker must show no initialization. | [Creator workflows](../editor.md#creator-workflows) |
| 151 | Keep | Check staged contents against product manifests and reject unapproved libraries and stale descriptors in reused directories. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 152 | Adapt | Keep internal reflection and type metadata independent from executable loading. Rebuild affected app roles, schema outputs and help after changes. | [Native Bevy design](../core.md#native-bevy-design) |
| 153 | Adapt | Separate approved platform dependencies such as optional Steam from guest loading and Mono probing. Test missing and incompatible versions with actionable errors. | [Platform decisions](../libraries.md#platform-decisions) |

### E155 · Current build and release consumers

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 157 | History | The selected f5e32ebb and b29b57a0 references identify legacy behavior. Require positive and deliberate failure fixtures for each replacement before retirement. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 161 | Adapt | Choose the native role before loading components. Match commands, help, required features and output names. Reject partial profiles and verify a clean host without developer feeds. | [Where work belongs](../README.md#where-work-belongs) |
| 162 | Adapt | Separate sources, features, registrations and links by profile. Use the same core in the headless test and server. Reject mixed artifacts and test without renderer, display, audio or editor. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 163 | Adapt | Generate current version and profile metadata without legacy template or registration inputs. Compare clean and incremental outputs after a profile switch. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 164 | Adapt | Distinguish engine, SDK, public API, template and product versions. Check launch identities and reject stale managed receipts and mismatched templates. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 165 | Adapt | Bundle the native editor with approved dependencies and explicit SDK references. Open without guest compilers and identify missing required helpers before use. | [Creator workflows](../editor.md#creator-workflows) |
| 166 | Adapt | Discover suites by actual owner and project type. Run world tests without project inputs and compare expected, selected, executed and passing IDs. No codec build can substitute for unrelated proof. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 167 | Keep | Use one inventory for staging, provenance, symbols, versions, attribution and final reruns. Reject stale addons, missing workers, missing notices and wrong origins. | [Release and compatibility](../acceptance.md#release-and-compatibility) |

### E169 · Build and validation workflows

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 171 | History | Seven supported historical CI rows from 18 all enabled Mono and disabled AccessKit. Neither the row count nor compilation proves native or accessible operation. | [Source record](../audit.md#source-record) |
| 175 | Adapt | Require actual native application, debug, release, dedicated and world-test coverage per platform. Compare intended and executed jobs and isolate guest compiler setup. Keep omissions pending. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 176 | Adapt | Pin the exact integrated revision and local upstream patches in every environment. A local override cannot qualify another revision. Remove inherited managed metadata from native inputs. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 177 | Adapt | Match jobs, names, flags, outputs and receipts to the current manifests. Reject stale restores, isolate C# feed checks and leave irrelevant conversion tests outside acceptance. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 178 | Keep | Verify focus, text editing, screen reader output, modal dismissal and trusted prompt access on installed game and editor. Exercise accessibility backend absence and startup failure. | [Game UI and shader assets](../editor.md#game-ui-and-shader-assets) |
| 180 | History | This plan changes no hosted job or setting. Inspect effective jobs and evidence before relying on them. | [Evidence rules](../acceptance.md#evidence-rules) |

### E182 · Startup and clock ownership at the selected engine

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 184 | Adapt | Select editor, client, standalone or server from trusted typed inputs before opening content. Adjacent legacy packs, settings and command arguments cannot change role, policy, registry or installed roots. | [Who owns what](../runtime.md#who-owns-what) |
| 185 | Keep | Keep debt, timers, constraints, navigation and Rapier under fixed simulation ownership. Trace stalls, two presentation-only frames, catch-up, pause, preview and replay. Preserve unpaid debt and count steps. | [One authoritative tick](../runtime.md#one-authoritative-tick) |

## E187 · 4 · First-party addons to migrate or retire

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 189 | History | The eight GDE inputs include two compatibility paths beyond six driver names. Reuse requirements and test vectors independently of wrappers. | [Source record](../audit.md#source-record) |
| 193 | Adapt | Replace gde-fastnoise2 wrappers with a native FastNoise2 and FastSIMD adapter. Verify seeds, encoded graphs, batch tiles, dispatch and generator identity. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 194 | Adapt | Select Glaze for platform data. Qualify typed documents, validation, BEVE, queries, comparable benchmarks and private conversions. Do not import public Variant wire or extension wrappers. | [Platform data](../core.md#platform-data) |
| 195 | Adapt | Replace gde-opus registration with the approved voice codec integration. Retain stateful encode, decode, reset, cancellation, packet loss and mute cases. Separate mixing and device ownership. | [Services and distribution](../libraries.md#services-and-distribution) |
| 196 | Adapt | Bevy owns archetypes, queries, transform and lifetime tracking. Recreate Friflo scene and physics outcomes with native entities. Reject unsupported old projects. | [Native Bevy design](../core.md#native-bevy-design) |
| 197 | Adapt | Replace gde-litenet with Lightyear and Replicon. Test real loopback, impairment, packet schema, per-peer baselines, visibility and recovery independently of pure message tests. | [Network and authority](../runtime.md#network-and-authority) |
| 198 | Adapt | Use ECS changes and audience policy in replication. Avoid a second compatibility identity map. Test private fields, destroyed entities and full resync. | [Network and authority](../runtime.md#network-and-authority) |
| 199 | Adapt | Replace JoltLN and copied drivers with Bevy fixed time, Lightyear history and Rapier snapshots. Preserve rollback, state capture and physics-boundary fixtures. | [Network and authority](../runtime.md#network-and-authority) · [One authoritative tick](../runtime.md#one-authoritative-tick) |
| 200 | Adapt | Replace both LimboAI routes with native ECS behavior services and guest decisions. Test transitions, cancellation and inspection, preserving vendor and distinct logo rights for any reused material. | [World services](../runtime.md#world-services) |
| 202 | History | Treat overlay test names as references only. Neither the old native LimboAI module nor its extension configuration belongs in the product. | [Source record](../audit.md#source-record) |
| 204 | Adapt | Leave egp-gde and csgen targets, wrappers and installers behind. Retain SDK generation and independent native checks. Move ownership, pins, notices, attribution and tests together before retiring any actual consumer. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

## E206 · 5 · Where replacement libraries overlap

See the [library decisions](../libraries.md) for implementation candidates, native alternatives and qualification. The register below retains the individual behavior and replacement criteria.

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 208 | Keep | Decide by workload and actual callers. A faster implementation of one format does not establish general compatibility or justify removal elsewhere. | [Selection order](../libraries.md#selection-order) |
| 212 | Adapt | Use FastNoise2 with FastSIMD for new grids and textures. Preserve caller behavior and verify generator identity, seams and owned resources before changing versions. No implicit legacy alias. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 213 | Adapt | Compare Glaze against current consumers for precision, errors, round trips and performance. Preserve Bevy's own glTF parsing. Migrate existing readers only after compatibility evidence. | [Platform data](../core.md#platform-data) |
| 214 | Adapt | Assign sessions to Lightyear and Replicon. Keep unrelated debugger and transfer clients independent. No inherited high-level network stack. | [Platform decisions](../libraries.md#platform-decisions) |
| 215 | Adapt | Centralize approved package downloads in a platform service. Verify proxy, cancellation, timeout and certificate handling. Consider libcurl only if the selected Rust route cannot meet a requirement. | [Services and distribution](../libraries.md#services-and-distribution) |
| 216 | Adapt | Select sherpa-onnx for offline recognition and synthesis. Verify locale, accessibility, cancellation and device changes while retaining captions and screen-reader services. | [Offline speech](../packages.md#offline-speech) |
| 217 | Adapt | Keep one qualified voice codec owner alongside mixing, device drivers, media decoding and independent speech inference. | [Services and distribution](../libraries.md#services-and-distribution) |
| 218 | Adapt | Use DuckDB for durable state, asset indexes and analytics in separate stores. Qualify offline operation and concurrent services. Keep resource identity and Bevy loading separate. | [One database engine](../packages.md#one-database-engine) |
| 219 | Adapt | Never mount a community archive as a project. Inventory actual pack, ZIP and compression callers, verify linked versions and review trusted exporter inputs separately. | [One package model](../packages.md#one-package-model) |
| 220 | Adapt | Distinguish content IDs, signed release metadata, provenance and transport protections. Preserve supported readers and verify compatibility before consolidation. Daybreak owns sensitive review. | [Services and distribution](../libraries.md#services-and-distribution) |
| 221 | Adapt | Use Bevy scheduling and measured worker budgets. Test Rapier, streaming, transfer and speech together before adding another executor. | [Platform decisions](../libraries.md#platform-decisions) |
| 222 | Adapt | Keep authored data, presentation and lifecycle distinct from gameplay authority. No second gameplay object per entity. Complete the whole editor surface inventory. | [Native Bevy design](../core.md#native-bevy-design) |
| 223 | Adapt | Use Rapier for both dimensions. Check obsolete settings before removing readers and leave Box and Jolt compatibility layers in the archive. | [Platform decisions](../libraries.md#platform-decisions) |
| 224 | Adapt | Use existing development diagnostics and optional profiling alongside stepping and inspections. Disable remote capture by default for public builds. | [Platform decisions](../libraries.md#platform-decisions) |
| 225 | Adapt | Use Landmass for paths and local steering. Feed 3D Rerecast meshes and a separate 2D input. Rapier owns physical movement. Submit bounded behavior requests without a second solver. | [Character navigation](../runtime.md#character-navigation) |
| 227 | Keep | Compare scalar and equal-grid noise with seams and CPU paths, real and invalid documents, matched transport inputs and equal durability. Record warm and cold latency distributions, allocation and memory. Reject faster results that change the outcome. | [Performance method](../acceptance.md#performance-method) |

### E229 · Required conversion work for shared callers

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 231 | Adapt | C1 qualifies Glaze with typed private conversions. Never expose arbitrary object deserialization to gameplay. Eliminate duplication only after consumer parity. | [Platform data](../core.md#platform-data) |
| 233 | Adapt | Cover resource data, help, settings, feature profiles, text commands and benchmark output individually. Retire only unused old commands. | [Creator workflows](../editor.md#creator-workflows) |
| 234 | Keep | Test debugger sequence numbers, exact integers, large string IDs, finite floats, escaped UTF-8, duplicates, nesting, sizes, offsets and deterministic field order. | [Creator workflows](../editor.md#creator-workflows) |
| 235 | Adapt | Check glTF, CSG if enabled, optional XR settings and project metadata. Exclude old Mono dumps and loader commands. Verify actual calls. | [First import](../editor.md#first-import) |
| 236 | Adapt | Share Glaze through schema-specific private adapters. Verify obsolete parser paths after consumer migration and limit public operations to typed schemas. | [Platform data](../core.md#platform-data) |
| 238 | Adapt | C2 uses a supervised platform service with typed transfer purposes and bounded streaming. No general guest URL operation. | [Services and distribution](../libraries.md#services-and-distribution) |
| 240 | Adapt | Combine catalog parsing and download handling. Keep the local installer independent of Workshop, use Steamworks for that channel and reject automatic project plugin or ZIP installation. | [Distribution](../packages.md#distribution) |
| 241 | Adapt | Accept exported glTF or GLB first. Any later Blender conversion must be an explicit isolated author action, never initiated by asset contents. | [First import](../editor.md#first-import) |
| 242 | Keep | Test approved destinations, certificate handling, redirects, resume, cancellation, status and size limits. Preserve separate debugger and transport users. | [Services and distribution](../libraries.md#services-and-distribution) |
| 243 | Keep | Audit retained compression and trusted export paths independently of installer removal. Community packages cannot mount project roots. | [One package model](../packages.md#one-package-model) |
| 245 | Adapt | C3 requires sherpa-onnx for both directions. Verify voice selection, locale, volume, rate, pause, resume, stop, status and events separately from captions and narration. | [Offline speech](../packages.md#offline-speech) |
| 247 | Adapt | Cover Windows and Linux display integrations including X11 and Wayland where supported. Keep headless servers independent of audio and inference. Repeat on later targets. | [Products and systems](../README.md#products-and-systems) |
| 248 | Retire | No inherited speech drivers, speechd wrapper or obsolete flags. Preserve unrelated text, system integration and audio dependencies with real consumers. | [Services and distribution](../libraries.md#services-and-distribution) |
| 249 | Keep | Require licensed offline voices per claimed locale. Test missing or removed models, device changes, focus loss and repeated cancellation. Offer text and report unsupported locales explicitly. | [Gameplay, editor and services](../acceptance.md#gameplay-editor-and-services) |
| 251 | Adapt | C4 uses FastNoise2 with FastSIMD. Preserve shared texture inputs, seed and recipe identity. Track aliases, upgrade entries, inspector settings and build options before changing a generator version. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 253 | Keep | C5 forbids project-selected native loading at startup, discovery, import, export or refresh. Only installed host identities select native components. No user toggle may revive project auto-loading. | [Creator workflows](../editor.md#creator-workflows) |
| 255 | Adapt | C5a retains built-in Git and scoped Wasm creator tools in the editor. A distinct authoring SDK uses the common versioned Wasm exchange and bindings. Exclude authoring imports and activation from gameplay and player builds. Qualify containment separately. | [Creator workflows](../editor.md#creator-workflows) |
| 257 | Keep | C5b compares stock operations, ABI, imports, capabilities, actual startup and package contents with tools present and absent. Verify clean and incremental export, upgrade, join and Workshop reject hidden tools and still play unaided. | [Creator workflows](../editor.md#creator-workflows) |
| 259 | Adapt | C5c retains familiar authoring controls through an independent editor workflow. | [Creator workflows](../editor.md#creator-workflows) |
| 263 | Adapt | Provide Create, Install, Enable and Disable for inert Wasm editor-tool records separate from gameplay addons. Compile the C++ interoperability example to Wasm. Second-machine discovery alone runs nothing. | [Creator workflows](../editor.md#creator-workflows) |
| 264 | Adapt | Bind explicit local enablement to the project, exact Wasm tool closure and authoring grants. A clone, pending activation, changed dependency or copied preference cannot auto-enable. Exercise revocation, cancellation and tools-off recovery. | [Creator workflows](../editor.md#creator-workflows) |
| 265 | Keep | Replace old feed extraction with explicit folder or archive import. Reject links, colliding names, installation hooks and misplaced native payloads. Distribution grants no execution rights. | [Creator workflows](../editor.md#creator-workflows) |
| 267 | Adapt | C6 gives GPUI window lifecycle and Bevy viewport input separate ownership, with independent preview simulation. Verify creation, save, close, restart, accessibility, export and isolated guest reload. | [First viewport](../editor.md#first-viewport) |
| 269 | History | The 372 Control hits including 230 editor files were incomplete leads. Enumerate actual WRECKSHOP windows and dynamic construction paths. | [Creator workflows](../editor.md#creator-workflows) |
| 273 | Keep | Exercise project chooser, file browser and settings via create, reopen, authorized selection, cancellation, keyboard focus, scaling and screen reader labels. | [Creator workflows](../editor.md#creator-workflows) |
| 274 | Keep | Resize and redock inspector, hierarchy and asset browser across displays. Restore layout, nested edits, selection and history and flag stale assets. | [Creator workflows](../editor.md#creator-workflows) |
| 275 | Adapt | Test viewport focus, animation playback, WESL feedback, guest stepping and isolated reload with only one input owner. | [Creator workflows](../editor.md#creator-workflows) |
| 276 | Keep | Check notifications, failed builds, documentation, launch, pause, source navigation and protected modal dismissal. | [Creator workflows](../editor.md#creator-workflows) |
| 277 | Adapt | Keep window and rendering services while replacing old widget assumptions. Require actual consumer coverage before removing UI code. | [First viewport](../editor.md#first-viewport) |
| 279 | Adapt | Inventory main and auxiliary windows, lazy menus, importer, debug tools, publishing, accessibility, Git, extensions, safe mode, preferences and errors. Record owner, view, test and platform result per surface. One inspector cannot close UI-01. | [Creator workflows](../editor.md#creator-workflows) |

## E281 · 6 · Complete candidate register for E

See the [library decisions](../libraries.md) for implementation candidates, native alternatives and qualification. The register below retains the individual behavior and replacement criteria.

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 283 | Adapt | Keep the 46 historical names traceable by function and relevant product. A smaller server or worker needs evidence before omitting a used path. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 287 | Retire | mono. Exclude host CLR from all products, retaining only explicitly packaged managed guest execution. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 288 | Adapt | noise. Route terrain and texture operations through the selected FastNoise2 and FastSIMD service. Verify both sets of fixtures. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) · [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 289 | Adapt | jolt_physics. Use Rapier 2D and 3D with snapshots, ownership and single-step proof. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 290 | Adapt | navigation_2d and navigation_3d. Verify Landmass agents and queries on planar 2D meshes and multi-level 3D Rerecast surfaces. Include headless routes, moving obstacles and overlapping floors. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) · [Character navigation](../runtime.md#character-navigation) |
| 291 | Adapt | freetype, msdfgen, text_server_adv and svg. Qualify actual text and vector services, fallback, scaled labels and icons in both toolkits. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 292 | Adapt | astcenc, basis_universal, bcdec, betsy, cvtt, dds, etcpak, ktx and texture_streaming. Separate offline encoding, runtime formats and mip residency from cell streaming. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 293 | Adapt | bmp, hdr, jpg, tga, tinyexr and webp. Test feature and catalog compatibility per importer, cook and playback target before omitting decoders. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 294 | Adapt | csg, fbx, gltf, gridmap, meshoptimizer, vhacd and xatlas_unwrap. Require named authoring, geometry or collision workloads and clean ordered dependency and export tests. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 295 | Adapt | glslang. Replace direct compiler entry points with the WESL path, auditing generated stages and transitive tools by use instead of deleting upstream dependencies by name. | [Shader source and compilation](../libraries.md#shader-source-and-compilation) |
| 296 | Adapt | lightmapper_rd and raycast. Qualify asset baking against a named need, retain editor picking and use Rapier for physical queries. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 297 | Retire | visual_shader. No legacy graph authoring, converters or compatibility defaults. Provide WESL source and typed tools. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 298 | Adapt | interactive_music, mp3, ogg, theora and vorbis. Verify media and voice separately, preserving needed playback while proving audio-free dedicated use. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 299 | Adapt | mbedtls. Inventory actual transport and certificate users before consolidating approved integrations. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 300 | Adapt | zip. Limit approved archive operations to needed tools, tracking pack mounting, compression dependencies and actual link paths independently. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 301 | Adapt | objectdb_profiler. Use development diagnostics with distinct public-release exclusions and test both configurations. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 302 | Trial | tilemap, camera and openxr. Review tiles, media devices and XR separately from gameplay cameras and editor dependencies. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |
| 304 | Adapt | Historical templates excluded betsy, cvtt, lightmapper_rd and xatlas_unwrap and omitted the profiler in release. Verify actual WRECKSHOP tool-only, debug and runtime splits with link and install evidence. | [Profile register for the 46 historical modules](../libraries.md#profile-register-for-the-46-historical-modules) |

## E306 · 7 · Ordered removal plan

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 310 | Adapt | R0 freezes current source, profiles, receipts, licenses, install paths and baseline expectations. Keep reproducible historical controls separate from shipping artifacts. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 311 | Adapt | R1 checks service startup, dependencies present and absent, headless independence and external compiler setup. Repeat real import and export at R3 and R5 and restore matched artifacts only. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 312 | Adapt | R2 qualifies Glaze, FastNoise2 with FastSIMD and Opus independently. Require one owner per profile, clean native standalone and replacement fixtures and a matched recovery build. | [Platform data](../core.md#platform-data) · [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 313 | Adapt | R3 combines stable hierarchy, simulation, streaming, prefab, persistence, deterministic state and isolated import. Verify seed refusal, undo and viewport. Restore a previous development revision without a legacy format switch. | [World services](../runtime.md#world-services) |
| 314 | Adapt | R4 uses one Lightyear and Replicon protocol throughout a session. Verify link impairment, correction, guest and host transitions and one owner at the declared supported load. Record the historical 128-player requirement as the separate PERF-01 stretch workload. Never combine mixed-protocol save writers. | [Network and authority](../runtime.md#network-and-authority) |
| 315 | Adapt | R5 replaces old tooling and installation paths with current SDK workflows, examples, Git recovery, C5c controls, trusted tools, external C# builds, notices and clean exports. Roll back host, SDK, tools and manifests together. | [Creator workflows](../editor.md#creator-workflows) |
| 316 | Adapt | R6 permits a scoped removal only after current consumers, settings and UI surfaces migrate. Check generated files, linking, stale installs and upstream diffs. Preserve a validated rollback and attribution. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

### E318 · Removal receipt for every candidate

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 320 | Keep | Require per-removal symbol, path, producer, owner, callers, migration case, expected behavior, allowed differences, revisions, profiles, shipped files, result and restore point. Resolve every caller and prevent double ownership. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 322 | Keep | Apply the five following checks to actual retirement proposals. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 324 | Keep | Check source, generated code, reflection, recipes, flags, settings, docs, install and dependency references against selected profiles. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 325 | Keep | Compare links, imports, runtime loads and installed files to approved profiles. Keep static attribution and reject unexpected libraries or duplicate registration. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 326 | Keep | Verify startup failure, operation, cancellation, supported reload, rejection, exports and shutdown across products and workers. Check leaked processes, worlds or handles and rerun relevant failure fixtures. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |
| 327 | Keep | Test existing installations, missing dependencies and rollback. Clean only verified install-owned files. Preserve authored content and prevent old code reactivation. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 328 | Keep | Review fixes against local patches, registrations, templates, callers and pins. Reject unintended restoration of retired behavior and retain notices, API differences and migration guidance. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 330 | History | The archived 24-hour full-upstream proposal and uncertain Actions status grant no synchronization, scheduling or hosting authority here. | [Source record](../audit.md#source-record) |
| 332 | Adapt | Keep upstream inspection separate from integration. Trace chosen updates, local adaptations, notices and tests in the six-subtree workflow. Reject obsolete loaders and align current guides. No automatic merge. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |
| 334 | Keep | Replacement intent confers no removal approval. Require consumers, tests, registration and delivery to have a working successor. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

## E336 · 8 · Source selections for qualification

See the [library decisions](../libraries.md) for implementation candidates, native alternatives and qualification. The register below retains the individual behavior and replacement criteria.

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 338 | History | Earlier release tags and peeled revisions are trial references only. Keep comparison inputs distinct from workspace pins, local patches and measured support. | [Source record](../audit.md#source-record) |
| 342 | Adapt | Wasmtime v52.0.1 f2806c6e is a comparison for worker semantics. Use the actual local engine subtree, Rust integration and public C ABI contract. | [Moving the guest contract](../audit.md#moving-the-guest-contract) |
| 343 | History | WASI SDK 35 cd0673ee was a trial beyond the original 29 environment. Verify current catalog pins before comparing compiler behavior. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 344 | Retire | NativeAOT-LLVM 527a5657 remains a historical comparison. Require real managed .NET 11+ behavior in the Wasm guest. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 345 | History | Luau 0.751 at 658989e5 was separate from the 0.710 baseline. Match actual compiler and interpreter identities for parity. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 346 | Retire | GameNetworkingSockets 1.6.1 d534c19a is superseded by Lightyear transport. Optional Steam services do not select gameplay transport. | [Platform decisions](../libraries.md#platform-decisions) |
| 347 | Trial | BLAKE3 1.8.9 3d2992d4 was proposed for content and replay identity. Qualify the chosen integration and domain contracts independently. | [Services and distribution](../libraries.md#services-and-distribution) |
| 348 | Trial | Tracy 0.15.1 460c346d is historical. Evaluate the existing Bevy profiling option on measured development workloads. | [Platform decisions](../libraries.md#platform-decisions) |
| 349 | Trial | libsodium 1.0.23 b31e1600 was a signing candidate. Daybreak owns the choice and release interoperability review. | [Services and distribution](../libraries.md#services-and-distribution) |
| 350 | History | DuckDB 2.0.1 8d78114e was the old pin. WRECKSHOP selects DuckDB independently. Verify a current Rust binding and native build for every local, analytical and hosted workload. Qualify Quack separately. | [One database engine](../packages.md#one-database-engine) |
| 351 | Adapt | sherpa-onnx is selected for both directions. The 2.0.4 4d40f91e trial pin remains historical. Verify selected version, model rights and measured costs. | [Offline speech](../packages.md#offline-speech) |
| 352 | Trial | ONNX Runtime 1.32.0 fab30a46 was a private CPU inference dependency. Qualify the actual selected backend and keep it out of headless requirements. | [Services and distribution](../libraries.md#services-and-distribution) |
| 353 | Trial | libcurl 8.24.0 e84766b6 remains a fallback for demonstrated transfer gaps with license and target review. | [Services and distribution](../libraries.md#services-and-distribution) |
| 354 | Trial | Drogon 1.9.14 3aae769c is a legacy backend candidate. Prefer separate Rust services if a service is needed. | [Services and distribution](../libraries.md#services-and-distribution) |
| 355 | Retire | EnTT 3.15.0 d4014c74 is reference material. Bevy alone owns the ECS. | [Platform decisions](../libraries.md#platform-decisions) |
| 356 | Retire | Replace Slang 2026.24.2 b657bfa7 as public compiler with Bevy's WESL route. Preserve bounded preparation and independent validation requirements. | [Shader source and compilation](../libraries.md#shader-source-and-compilation) |
| 357 | Retire | SPIRV-Tools 262bdab4 was an old direct-SPIR-V trial. Verify the selected backend contract and reachable toolchain separately. | [Shader source and compilation](../libraries.md#shader-source-and-compilation) |
| 358 | History | b824a462 was private validator grammar input. Keep different backend requirements and headers isolated. | [Pipeline checks](../editor.md#pipeline-checks) |

### E360 · EGP-Wasm reference evidence for 0B

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 362 | History | LAB-05 used 3bfc9906 plus working changes before LAB-06. Require matching source, toolchain, outputs and full identities. If unavailable, label a new comparison instead of claiming reproduction. | [Source record](../audit.md#source-record) |
| 366 | History | LAB-05 linked 57 sources, suite b4d6aea9, dashboard d3523867, C++ module 9d211b69 and seven-entry catalog 9a7b3955. A newer catalog cannot verify the old run. | [Moving the guest contract](../audit.md#moving-the-guest-contract) |
| 367 | History | The old suite recorded 12 variants, eight masks, 147 positive, 191 rejected and retried, 252 policy and 169 group checks, 71 replies in five modes and two 36,000-tick runs. Seven contacts came from separate GPU evidence. | [Moving the guest contract](../audit.md#moving-the-guest-contract) |
| 368 | History | Eight cost jobs included three memory, three timing and two group or residency checks. Preserve the distinction between raw samples and derived comparisons. | [Performance method](../acceptance.md#performance-method) |
| 369 | History | NativeAOT and trimmed Mono data predate the full managed trial. Require fresh untrimmed .NET 11+ measurements, including deferred use. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 370 | History | The earlier evidence counted 15 staged, six release, 18 installed and eight image files for four views. Use only as a limited comparison. | [Graphics](../acceptance.md#graphics) |
| 372 | History | Keep the Windows 26300, Wasmtime 52.0.1, WASI 29, Zig 0.17.1, Rust 1.90, Luau 0.710, QuickJS 2026-06-04, TS 5.9.3 and Node 26.15.1 baseline separate. Box3D, EnTT, SDL and Slang have no selection authority. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 374 | Keep | For the comparison use three fresh processes, first touched owner minus baseline, then (16 touched minus one) divided by 15. Record seven 65,536-tick samples with 512 contacts each per process, median of medians and range. Exclude these numbers from engine budgets. | [Performance method](../acceptance.md#performance-method) |
| 378 | History | C baseline first and additional owner bytes 2,543,616 and 75,366. Median 470.29 ns per tick over 470.22–561.68. | [Performance method](../acceptance.md#performance-method) |
| 379 | History | C++ baseline first and additional owner bytes 2,621,440 and 75,913. Median 536.53 ns per tick over 522.65–763.54. | [Performance method](../acceptance.md#performance-method) |
| 380 | History | JavaScript baseline first and additional owner bytes 12,382,208 and 413,423. Median 2160.05 ns per tick over 1969.35–2659.44. | [Performance method](../acceptance.md#performance-method) |
| 381 | History | Luau baseline first and additional owner bytes 9,740,288 and 543,130. Median 1553.50 ns per tick over 1306.39–2227.86. | [Performance method](../acceptance.md#performance-method) |
| 382 | History | Rust baseline first and additional owner bytes 2,314,240 and 76,732. Median 466.74 ns per tick over 445.69–793.57. | [Performance method](../acceptance.md#performance-method) |
| 383 | History | TypeScript baseline first and additional owner bytes 13,164,544 and 418,611. Median 3637.08 ns per tick over 2918.23–4212.13. | [Performance method](../acceptance.md#performance-method) |
| 384 | History | Zig baseline first and additional owner bytes 2,494,464 and 77,005. Median 463.49 ns per tick over 449.06–773.78. | [Performance method](../acceptance.md#performance-method) |
| 386 | Keep | Separate cold, cached, parked and restored costs. Distinguish pages, residency, working set, private commit, load delta and files. Count heaps once, apportion shared spans, expose unassigned memory and retain concurrency and sampling. Uneven historical trials cannot choose a scheduler. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 388 | History | LAB-06 used SDK 11.0.101 and 11.0.1 packs with 385 extracted files, including 181 reserved framework names totaling 23,150,640 bytes. Verify archive and linked image inventories separately. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 392 | History | Mono WASI runtime pack comparison 28,071,915 bytes, digest beginning d3e8cf12. Verify full selected hashes in the tool lock. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 393 | History | WebAssembly WASI SDK comparison 4,774,371 bytes, digest beginning 094191df. Check it independently of the runtime pack. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 394 | History | MonoTargets SDK comparison 439,712 bytes, digest beginning 11391726. Record selected build inputs separately. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 396 | History | The old runtime-only build produced 24,762,855 bytes with digest beginning 4d37d864 and 181 verified physical image ranges. Check physical bytes separately from symbol addresses and execution. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 398 | History | G6 recorded 22 typed Preview 1 imports, eight functions, one memory, 361 to 1,024 pages, a 1,612-entry table and no implicit start. Verify permissions and actual managed behavior independently of static shape. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |
| 400 | History | G6 build 04 produced a 31,324-byte three-record v1 bundle after three failures. The early verifier failed before inspection. Require a corrected exact-pair check separately from execution, collection and multi-owner evidence. | [Guest lifecycle and conformance](../runtime.md#guest-lifecycle-and-conformance) |

### E402 · Local sources and disposition

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 406 | Retire | Historical Jolt 9ef19142 is superseded. Verify both Rapier integrations, selected features, patches and deterministic behavior where promised. | [Platform decisions](../libraries.md#platform-decisions) |
| 407 | History | Recast 6dc1667f predates the later navigation source. Keep it as comparison evidence only. Qualify Landmass and Rerecast on matching routes and agent traces. | [Character navigation](../runtime.md#character-navigation) |
| 408 | Adapt | FastNoise2 and its FastSIMD dependency are selected. Treat c35d6041 as an old lookup only. Lock and qualify the actual inputs, dispatch and tile outputs. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) |
| 409 | Adapt | Glaze is the chosen integration to qualify. The historical ee58258b pin is a comparison input only. Pin and validate the actual selected source and toolchain. | [Platform data](../core.md#platform-data) |
| 410 | Adapt | Opus 02ba31e1 is historical. Pin and qualify the actual codec and each enabled voice profile. | [Services and distribution](../libraries.md#services-and-distribution) |
| 411 | Retire | LiteEntitySystem 81d047aa stays a licensed reference. No executable project dependency. | [Platform decisions](../libraries.md#platform-decisions) |
| 412 | Retire | LiteNetLib aa6d03e5 predates the G-new pin. Neither one enters shipped sessions. | [Platform decisions](../libraries.md#platform-decisions) |
| 413 | Retire | Friflo 3929d8ea is a historical comparator. Use only Bevy ECS for current storage. | [Platform decisions](../libraries.md#platform-decisions) |
| 414 | Retire | LimboAI fb3ff803 supplies test ideas only. Exclude its UI, runtime and generated dependencies. | [Navigation, terrain and authoring](../libraries.md#navigation-terrain-and-authoring) |
| 415 | Retire | EGP-CPP 8d1af3a2 is unnecessary. Keep public binding generation independent of editor extensions. | [Platform decisions](../libraries.md#platform-decisions) |
| 417 | Keep | Bind local patches and exact content to upstream pins, maintaining origin and license information in the subtree workflow. | [Boundaries for new dependencies](../audit.md#boundaries-for-new-dependencies) |

### E419 · What is still needed for a production lock

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 421 | Keep | Require source, archive and patch identities, licenses, target features, compiler, ABI options, transitive versions, recipe, links, installed hashes and actual tested consumers per eligible product and platform. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 423 | Adapt | Qualify the selected Lightyear transport closure including its actual supporting libraries. Check Steamworks SDK access and redistribution separately and exclude provider files from unrelated targets. | [Platform decisions](../libraries.md#platform-decisions) |
| 424 | Adapt | Match Wasmtime integration and guest contracts. Record C++ sysroot and actual managed imports, export signatures and payloads. Recheck after framework or tool changes without imposing a host .NET requirement. | [Guest toolchains](../libraries.md#guest-toolchains) |
| 425 | Keep | Verify the actual sherpa-onnx build, inference backend, tokenizer, locale models and voice rights separately. No implicit downloads or developer cache requirement. | [Offline speech](../packages.md#offline-speech) |
| 426 | Adapt | Use Rust services over embedded DuckDB. Keep a pinned Quack trial within the hosted boundary. Exclude local on-demand and project extensions, unqualified pairs and silent switches. Retest identical workloads and escalate any change of backend or scope through Voice. | [One database engine](../packages.md#one-database-engine) |
| 427 | Keep | Verify actual transfer libraries, terms and certificate policy. Keep server-only dependencies outside game installs and never switch paths on policy failure. | [Services and distribution](../libraries.md#services-and-distribution) |
| 428 | Adapt | Pin WESL, Bevy compiler inputs, validator, transformations and backend dependencies together. Audit generated assets, licenses, loads and private build inputs. No ad hoc compiler, plugin discovery or shell fallback. | [Shader source and compilation](../libraries.md#shader-source-and-compilation) · [Pipeline checks](../editor.md#pipeline-checks) |
| 430 | Keep | Missing selected-feature lock entries block release. Track unresolved build-dependent hashes, model rights and service ownership without embedding credentials. | [Release and compatibility](../acceptance.md#release-and-compatibility) |

## E432 · 9 · Shader delivery audit

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 434 | Adapt | Separate GPU admission from Wasmtime limits. Verify every trusted Bevy and creator WESL producer before changing a production route. | [Shader source and compilation](../libraries.md#shader-source-and-compilation) · [Pipeline checks](../editor.md#pipeline-checks) |
| 438 | Adapt | Provide WESL editing, highlighting, completion, preview and diagnostics using the same checks as export and runtime. | [Creator workflows](../editor.md#creator-workflows) |
| 439 | Keep | Keep built-in shaders private and isolate package sources from raw loading and the global asset namespace. | [Shader assets](../editor.md#shader-assets) |
| 440 | Keep | Allow approved shader IDs and typed parameters only. No direct guest assignment of shader source. | [Shader assets](../editor.md#shader-assets) |
| 441 | Keep | Resolve declared logical imports within bounded input trees at preview, cook and load. Reject cycles, undeclared inputs and ambient search. | [Pipeline checks](../editor.md#pipeline-checks) |
| 442 | Keep | Version per-stage built-ins, outputs, limits and reflected types. Do not expose new host capabilities automatically. | [Pipeline checks](../editor.md#pipeline-checks) |
| 443 | Adapt | Apply policy to the expanded WESL result and actual resources. Checking raw source strings alone cannot establish compliance. | [Shader source and compilation](../libraries.md#shader-source-and-compilation) · [Pipeline checks](../editor.md#pipeline-checks) |
| 444 | Retire | Reject GLSL and RDShaderFile payloads including nested cases. Keep trusted engine tooling separate from creator inputs. | [Shader assets](../editor.md#shader-assets) |
| 445 | Retire | Drop graph authoring, aliases and converters without removing other useful graph-shaped editor controls. | [Shader assets](../editor.md#shader-assets) |
| 446 | Adapt | Bind approved layouts through Bevy material and UI pipelines. Verify debug, shadow, clipping and default behavior. | [Visual quality](../editor.md#visual-quality) |
| 447 | Adapt | Keep creator parsing and preparation bounded and isolated, with platform-owned flags and validation of transformed output. | [Pipeline checks](../editor.md#pipeline-checks) |
| 448 | Keep | Exclude renderer handles and arbitrary bytecode from guest tables. Compare declared layouts against independent final reflection and actual allowed bindings. | [Pipeline checks](../editor.md#pipeline-checks) |
| 449 | Keep | Use owner-scoped local caches outside shipped code and source packs. Recheck eligibility and integrity on reuse. | [Pipeline checks](../editor.md#pipeline-checks) |
| 450 | Adapt | Only Bevy creates live device objects. Keep the compiler away from the device and qualify features and pipeline policy before creation. | [Pipeline checks](../editor.md#pipeline-checks) |
| 451 | Adapt | Check internal compiler consumers and public material paths separately. No guest-facing direct source or binary operation. | [Pipeline checks](../editor.md#pipeline-checks) |
| 452 | Adapt | Record imports and stage metadata. Rebuild after shared source edits and tool or player profile changes. Compare with clean output. | [Pipeline checks](../editor.md#pipeline-checks) |
| 453 | Adapt | Audit active dependencies, dynamic or system links, installed files and generated targets after S5. Reject obsolete application paths without stripping unrelated Bevy internals. | [Graphics](../acceptance.md#graphics) |
| 454 | Keep | Name counters for actual producers. Any retained optimization or specialization needs renewed output and binding checks before use. | [Pipeline checks](../editor.md#pipeline-checks) |
| 455 | Adapt | Package the drone material as WESL with typed pose_blend. Compare vertex trajectories, instance count and color without a managed host. | [Visual quality](../editor.md#visual-quality) |
| 456 | Adapt | Replace managed compute smoke with native Bevy and public operation cases. Verify actual outputs on cold and warm paths with current manifest labels and reject publisher binary inputs. | [Pipeline checks](../editor.md#pipeline-checks) |

### E458 · Compiler inputs and evidence

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 460 | History | Earlier glslang b5782e52, SPIR-V b824a462 and Reflect ef913b3a differed from later headers. Disabled optimization does not prove validation. Check final interfaces independently. | [Pipeline checks](../editor.md#pipeline-checks) |
| 462 | Adapt | Different validator and renderer header pins motivate a complete S1 trial. Require application policy, resource, graphics-state and cost checks beyond structural validity. | [Pipeline checks](../editor.md#pipeline-checks) |
| 464 | History | The old 126 GLSL paths, 116 markers in 38 files and separate compute and drone cases guide the S0–S6 review. Count actual producers and requested pipelines independently. | [Graphics](../acceptance.md#graphics) |
| 466 | Adapt | Separate parser, worker and cache concurrency cases from packaged hardware evidence. Respect old local edits and rerun applicable CPU and GPU checks independently. | [Pipeline checks](../editor.md#pipeline-checks) |

## E468 · 10 · First-party scene and resource dispositions

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 470 | Adapt | Classify each of the 47 scenes and one resource by behavior. Inspect supporting scripts, assets and assertions before claiming successor parity. No Godot format loader. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 474 | Adapt | N3 and S3–S4 replace Signal Recovery with an original public guest exercising entity interactions, instancing and drone pose blending. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 475 | Adapt | R5–R6 check three export and clean-install cases for stale native payloads and correct built-in services. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 476 | Adapt | N2 replaces three managed or extension glue checks with schema generation, ABI conformance and handle bounds. The private GDE ABI retires. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 477 | Adapt | R3 checks the default Rapier owner and ECS binding. N2 verifies guest queries and mutations. N3 covers restoration and event order across both dimensions. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 478 | Adapt | N1 and N4 cover new project, harness, release launch, ID discovery and failure shutdown. Require balanced teardown. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 479 | Adapt | Replace Friflo examples with Bevy instance batches, entity lifetime and scene hierarchy. Verify a single live simulation. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 480 | Adapt | R3 and R5 recreate data, contract, transitions, navigation, interruption and debugger scenarios through Bevy services and Wasm decisions. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 481 | Adapt | R2 and stage 4 cover four codec cases including normal, malformed and missing frames, reset, mute and cancellation. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 482 | Adapt | R2 compares bounded FastNoise2 and FastSIMD samples, tile edges and generator recipes. Refuse incompatible legacy seeds. | [Terrain and procedural textures](../core.md#terrain-and-procedural-textures) · [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 483 | Adapt | C1 and R2 qualify Glaze on typed documents, queries, BEVE, invalid input, benchmarks, round trips and private conversion. No generic Variant wire route. | [Platform data](../core.md#platform-data) · [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 484 | Adapt | R4 separates socket-free contract tests from real Lightyear connections, impairment, audience and join checks. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 485 | Adapt | R4 converts three JoltLN tests to Rapier and Lightyear history, both dimensions, replay, resync and exactly-once effects. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 486 | Adapt | R5 verifies scroll, selection, focus, keyboard and resize in native UI on Windows and eventually supported Linux display paths. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 487 | Adapt | S0, S5 and S6 require startup, window, surface recreation and actual compute outputs on selected native backends. | [Scene and resource cases](../coverage/fixtures.md#scene-and-resource-cases) |
| 489 | Keep | Preserve archived expectations. Any WRECKSHOP retirement requires tested replacements and cleanup of active entry points, manifests and packaging references. | [Native and guest foundation](../acceptance.md#native-and-guest-foundation) |

### E491 · Project files, test drivers and export presets

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 493 | Adapt | Track 35 project and build files separately from scenes. Include all 14 project descriptors, 15 C# projects, two solutions, two presets and the props and targets files. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 497 | Retire | Replace copied LiteNet references with explicit Lightyear dependencies. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 498 | Adapt | Replace the demo project, workspace and main-scene selection with a public package, native workspace and named experience. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 499 | Adapt | Cover the project without a sibling C# file and verify explicit target-specific export inputs. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 500 | Adapt | Rebuild the glue fixture around externally built guest bindings and remove the old host setup. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 501 | Adapt | Replace the export test project, solution, preset and launch descriptor with installed artifact checks and exact manifests. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 502 | Adapt | Test default Rapier ownership independently of Jolt or managed bootstrap. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 503 | Adapt | Verify reproducibility and restore under declared Rapier and schedule settings. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 504 | Adapt | Create and reopen a native blank project without Sandbox or a compiler. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 505 | Adapt | Use an independent headless 2D fixture with explicit features. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 506 | Adapt | Replace implicit MSBuild overlay imports with named, isolated test inputs. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 507 | Adapt | Test failure unwind and clean shutdown without a managed entry point. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 508 | Adapt | Keep the swarm protocol as a distinct synthetic load fixture, separate from WAN qualification. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 509 | Adapt | Test compiler-specific offline dependencies separately from host startup. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 510 | Adapt | Discover package tests by ID with their own inputs and installed application targets. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 511 | Adapt | Replace managed scrolling startup with a native focus and sizing fixture. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 512 | Adapt | Use Bevy and WESL for renderer startup and compute output checks. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 513 | Adapt | Recreate surfaces after resize and verify presentation and resource retirement. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 514 | Adapt | Verify window creation, focus, minimize, return and clean teardown. | [Project and export inputs](../coverage/fixtures.md#project-and-export-inputs) |
| 516 | Keep | Use explicit per-target exports and inspect actual bytes including projects without managed sources. Omit editor tools, server-private content, build inputs, user data, caches and obsolete settings. | [Release and compatibility](../acceptance.md#release-and-compatibility) |
| 517 | Adapt | Use explicit native project selection, staging and test runners. Verify independence from legacy project files, MSBuild, extension lists and host SDKs. | [Where work belongs](../README.md#where-work-belongs) |
| 518 | Adapt | Keep the prior 249 bots, one human and 32,768 entities as a historical protocol stress comparison. Verify identities, filtering, rejoin, impairment and overload refusal independently of the yard and real WAN checks. | [Network and authority](../runtime.md#network-and-authority) |
| 519 | Adapt | Archive old Mono editor package policy. Test an offline C# build from a controlled compiler feed and native startup with neither SDK nor feed. | [Guest toolchains](../libraries.md#guest-toolchains) |

## E521 · 11 · Validation registry and baseline repairs

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 523 | Adapt | Classify the 45 checks by purpose. Preserve the historical 33 source, four native and eight runtime breakdown and Linux-specific sanitizer. Drop old host .NET needs from six runtime gates. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 525 | History | At f5e32ebb only 154 of 155 inputs and 213 of 215 uses resolved. Two stale physics.py references failed before execution. No fix to the archived project. | [Validation entries](../coverage/fixtures.md#validation-entries) |

### E527 · First integration revision

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 529 | Retire | Do not recreate removed recipes or hide missing files. Use the actual WRECKSHOP dependency graph. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 533 | Adapt | libraries-inventory tracks real acquisition, provenance and active recipes. Exclude deleted physics inputs. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 534 | Adapt | build-adapter-flag-argv includes compiler discovery and warning policy in the consumed input set. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 535 | Adapt | build-vendor-patches tracks actual patches, provenance, acquisition and service-specific recipe dependencies including audio when used. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 537 | Adapt | The historical projection of 219 resolved references to 155 paths was static. Test each selected manifest with deliberate omissions, changed dependencies and unrelated edits. Capture outcomes against matched build identities. | [Validation entries](../coverage/fixtures.md#validation-entries) |

### E539 · Successors for all 45 entries

| Line | Decision | WRECKSHOP requirement or disposition | Plan |
| ---: | --- | --- | --- |
| 541 | Keep | Every legacy ID needs a linked replacement or retirement reason. Inherited names cannot count as execution proof. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 545 | Adapt | N1, R1 and R5 cover native registration, guest bindings, cold and warm generation and CLI ownership. Exclude an obsolete extension cache. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 546 | Adapt | N0, R0 and R5 require build evidence, declared input ownership, real CPU and physical execution receipts and intentional failures. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 547 | Adapt | N1 and R1 verify adapter behavior, tool lookup, warnings, exact flags and link plans independently of developer SDK discovery. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 548 | Adapt | N0, R0 and R2 verify source manifests, effective features, input hashes, patches and offline behavior. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 549 | Adapt | N2 and N4 restrict .NET and feed validation to the external C# toolchain and verify native host independence. Retire old engine SDK policy. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 550 | Adapt | R3 and R5 qualify manifest-bound export, request identity, retention, host selection, lifecycle, candidate matching and launcher behavior. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 551 | Adapt | R5 tests native scrolling and current help, diagnostics and command flags. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 552 | Adapt | S0–S6 preserve device boundary, cache stress and Linux-only race checks. Keep Linux graphics unverified in the current phase. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 553 | Adapt | N3 and R3–R4 move ownership, rollback, default and 2D physics to Bevy, Lightyear and Rapier. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 554 | Adapt | N1–N4 replace managed disposal, quit and creation cases with typed lifetimes, clean failure shutdown and blank projects. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 555 | Adapt | R2, R5 and R6 map service coverage, installed names and OS resources and explicitly retire Friflo-only patch assertions. | [Validation entries](../coverage/fixtures.md#validation-entries) |
| 556 | Adapt | R5, N4, R6 and N5 check exact final files on clean installation and upgrade. Fail missing artifacts, stale extras, wrong targets or incorrect attribution. | [Validation entries](../coverage/fixtures.md#validation-entries) |

## Source formatting

Each original heading carries its line number above. The following physical lines complete the count. Table headings supply column names to their associated decisions.

**Table headings (26)**
24, 37, 49, 64, 74, 89, 111, 139, 159, 173, 191, 210, 261, 271, 285, 308, 340, 364, 376, 390, 404, 436,
472, 495, 531, 543.

**Table dividers (26)**
25, 38, 50, 65, 75, 90, 112, 140, 160, 174, 192, 211, 262, 272, 286, 309, 341, 365, 377, 391, 405, 437,
473, 496, 532, 544.

**Code fences (2)**
107, 109.

**Empty lines (136)**
2, 4, 6, 8, 10, 16, 19, 21, 23, 30, 32, 34, 36, 42, 44, 46, 48, 55, 57, 59, 61, 63,
71, 73, 78, 80, 84, 86, 88, 94, 96, 98, 100, 102, 104, 106, 110, 134, 136, 138, 154, 156, 158, 168,
170, 172, 179, 181, 183, 186, 188, 190, 201, 203, 205, 207, 209, 226, 228, 230, 232, 237, 239, 244, 246, 250,
252, 254, 256, 258, 260, 266, 268, 270, 278, 280, 282, 284, 303, 305, 307, 317, 319, 321, 323, 329, 331, 333,
335, 337, 339, 359, 361, 363, 371, 373, 375, 385, 387, 389, 395, 397, 399, 401, 403, 416, 418, 420, 422, 429,
431, 433, 435, 457, 459, 461, 463, 465, 467, 469, 471, 488, 490, 492, 494, 515, 520, 522, 524, 526, 528, 530,
536, 538, 540, 542.
