# Standalone editor and content pipeline

[Plan](README.md) · [Editor root](../../editor/README.md) · [Runtime](runtime.md) · [Creator API](creator-api.md) · [SDK tests](sdk-tests.md) · [Diagnostics](diagnostics.md) · [Delivery](packages.md) · [Acceptance](acceptance.md)

**Confirmed in voice mode · [D-18](decisions.md).** Build the standalone Rust editor as one Bevy application. Bevy owns the windows, event loop, input, UI layout and rendering. Use [Feathers](../../engine/bevy/crates/bevy_feathers/src/lib.rs) for editor widgets and Bevy cameras for the scene views. The game keeps its own Bevy UI. Leave SDL3 out. Target Windows and Linux first, then Apple silicon macOS. There is no editor executable yet.

## Authoring and play boundary

**Confirmed in voice mode.** Creators develop for WRECKSHOP. Native Rust owns the Bevy integrations and diagnostic collection. WRECKSHOP exposes selected capabilities as typed operations and diagnostic records. Optional authoring and analysis views use those operations. Bevy types, raw engine state and engine API mirrors stay outside the creator SDK.

An extension describes a panel, its fields and its actions through the authoring API. The editor builds the widgets, routes events by tool and document handle, and applies edits through the same undoable commands as the stock inspector. A scene tree selects a persistent object ID. The host resolves its current Bevy entity and drops stale selections after deletion or reload. Keep dock layout, widget state, cameras and inspection entities out of saved scenes and exported content.

All creator-written development tools and editor extensions run as Wasm guests, including tools written in C++. They use a distinct editor-only operation set on the common versioned public Wasm C ABI. The authoring host owns tool discovery, local activation, document edits and cleanup. Creator DLLs and direct Bevy links are outside this model. The editor-only operation set is unavailable in player and server contexts.

Play starts a separate session from a disposable snapshot through the standard native Rust loader. It runs the selected WRECKSHOP project with its resolved experience, mode, addon and dependency graph, settings and realm profiles. That loader alone integrates gameplay with Bevy and its libraries. Editor Play, clients and servers share the public ABI and Wasm guest path for project logic, including Sandbox and first-party projects. Data, assets and WESL use their own payload paths. See the [Wasm gameplay boundary](core.md#wasm-gameplay-boundary).

When an authored feature needs a gameplay operation, define its bindings, assign one modular Rust owner, prove the operation through an existing Bevy plugin or a thin adapter, and expose it through the public Wasm C ABI. Reuse one independently removable implementation across consumers. Pure authoring functions can stay in editor modules without a gameplay plugin. Keep movement ABI v2's record layout and behavior. [D-15](decisions.md) renames only its symbols.

## Editor modules

Keep startup thin. Implement only the modules needed by a working feature. Keep editor dependencies out of client, server, worker and shipped game packages. Use the same small subject names for source, tooling, tests and validation.

Rendering & UI leads the editor and each module below. A named partner
owns its stated part. Cook and packaging belong to Tooling & Builds. Editor
tool contracts belong to Shared. Daybreak reviews the protected
boundaries. The [team roster](../team.md) defines the roles.

| Planned folder and run subject | Responsibility | First independent test | Lead and partners |
| --- | --- | --- | --- |
| `editor/interface/` | Bevy UI and Feathers docks, menus, scene tree, inspectors, text fields and accessible navigation | Dock, move and restore a panel. A modal takes priority over the viewport and returns focus to the correct field. | Rendering & UI |
| `editor/viewport/` | Basic authoring view and native Bevy services for rendering, camera, picking, gizmos and preview data | Resize at different display scales, pick the same object and check pixel coordinates after docking. | Rendering & UI |
| `editor/input/` | Route Bevy input to the active context and manage focus, pointer capture and shortcuts | Hold movement, click a number field, type, switch windows and return. No stuck movement or double action. | Rendering & UI |
| `editor/scene/` | Authored scene, selection by stable ID, edit transactions, undo, redo and recovery | Change a transform from both inspector and gizmo. Undo each edit once and reopen the saved result. | Rendering & UI |
| `editor/assets/` | Source browser, previews, import recipes, dependencies and reimport reports | Reimport a renamed mesh without breaking an overridden material or duplicating its collider. | Rendering & UI, with Tooling & Builds on cook and packaging |
| Editor tool host | Editor-only Wasm operations, local tool lifecycle and typed access to document and diagnostic services | Enable a selected tool, use its inspector, then disable it during an import and verify cleanup. | Rendering & UI, with Shared on tool contracts |
| `editor/play/` | Disposable project snapshot, standard platform session, local server, test clients, diagnostic links and play/stop | Run a guest through the standard loader, stop and reopen. Authored state remains unchanged except for edits explicitly applied through a transaction. | Rendering & UI |

Keep runtime schemas and reusable asset rules in the shared platform or SDK. Editor controls call those same interfaces. Test actual experience compositions under their own subject. Keep `editor/viewport/` validation distinct from game client rendering checks. A sample editor trace is `.data/logs/editor/viewport/2026-12-27_15-10-00-focus/` with matching testing and validation folders. Follow the [common retention policy](../organization.md#run-history).

## Core and optional tools

**Confirmed in voice mode.** Keep the editor useful with every extension disabled. Its native core owns the window and focus, project loading, shared documents, undo and save, a basic viewport, extension discovery and recovery, and the standard Play handoff. Essential platform services provide supported asset import and cook, export, project diagnostics and recovery. Features belong in the core only when they fulfill a named core responsibility. Advanced authoring tools use the public editor Wasm operations, including first-party tools. Prefer separately toggled Wasm extensions for the non-basic tools we ship.

A bundled extension is included with the editor. It remains optional to projects and game packages. Show a tool's settings, declared authoring dependencies and availability separately from the game's profiles and dependencies. Keep activation local to the editor. Open with disabled tools off. Safe mode opens with all extensions off. Enable, disable and reenable tools individually. Disabling a tool closes its views, cancels its pending work and retires its callbacks while retaining document edits and their undo history. Reenable with fresh handles and the tool's saved settings. Show missing tool dependencies as an authoring issue. Stock tools can open, edit, recook and play the standard project output without the extensions that produced it.

Editor tool packages live in `editor-tools/`, created with the first real package ([D-11](decisions.md)).

The map describes planned workflows. Optional views use the same operations available to a separately authored tool. External programs work through supported project files, source and asset formats, and the shared CLI.

| Workflow | Stock editor and shared services | Optional first-party Wasm tools and external integrations |
| --- | --- | --- |
| Start a 2D or 3D game | Open a blank project, select its mode and profiles, and inspect resolved dependencies. Save a scene and run it through Play. | Optional template and setup tools produce ordinary projects. External source tools use the same project model and CLI. |
| Build scenes and prefabs | Place simple 2D and 3D shapes, lights and cameras. Select and move objects in the viewport, edit properties, and save scenes and prefabs with undo. | Optional placement, lighting and prefab tools can batch edits, preview changes and manage overrides. Import models from Blender or standard 2D assets from external art tools. |
| Import assets and set up presentation | Import and reimport supported meshes, textures and audio. Assign materials, clips, cues and camera settings by reference. Preview the result in the viewport or Play. | Optional asset inspection, animation and audio tools edit standard recipes and scene data. External art and audio tools supply source assets. |
| Set up physics and navigation | Edit body, collider, joint and navigation inputs in scene properties. Run the shared build steps and inspect results in Play. | Optional overlays and setup tools use typed physics and navigation observations. External packages supply supported geometry and inputs. |
| Add controls, UI and behavior | Edit action bindings and connect typed events to existing Wasm actions. Author game behavior through the public SDK. Play to check focus, remapping and camera changes. | Optional connection and layout tools edit the same data. Use an external code editor and the SDK compiler, completion and source navigation. |
| Play and diagnose | Start a local session or one server and two clients from a profile. See startup status, package failures and basic diagnostics. Stop and return to the saved document. | Optional inspector, debugger and profiler views consume typed records. External source debuggers and the shared CLI use the supported diagnostic paths where symbols and targets permit. |
| Export, publish and recover | Cook and export with shared validation, inspect the output and dependencies, and preview publishing. Reopen or recover documents and projects with optional tools disabled. | Optional publishing and Git views use the existing release and repository workflows. External Git, CLI and the supported distribution tools share the same project outputs. |

## First viewport

**Current scope · [D-25](decisions.md).** Run all editor checks on Windows x64 only, including headless document, import and input-routing tests. Defer Linux setup and all Linux execution to launch qualification. Repeat the headless checks there and verify the viewport on Linux hardware before launch. Qualify Apple silicon macOS separately for its follow-up.

Keep one implementation of scene commands, undo, docking, focus routing and the Wasm authoring contract across platforms. Use Bevy's window and input services first. Isolate any native file picker, clipboard or accessibility integration behind a small adapter in its owning module. Translate native results into shared events at that boundary. Keep OS handles and absolute machine paths out of documents and guest operations.

1. Use the workspace's [pinned Bevy features](../../engine/bevy/Cargo.toml) and register Feathers once in the editor. Check toolchain compatibility, notices and the locked feature graph for each product separately. Keep authoring widgets and plugins out of the shipping client and server. Use one desktop event loop and one Bevy renderer for the editor.
2. Dock a scene view beside a tree and a property inspector. After UI layout, map the visible content rectangle to physical pixels on the owning window and set the [camera viewport](../../engine/bevy/examples/3d/split_screen.rs). Draw the scene and overlay UI in order without clearing the scene underneath. Use the same rectangle for picking and gizmos. Skip hidden or zero-sized views and reject pointer hits outside the active view. No second engine instance, hidden window or frame transfer between UI frameworks is needed.
3. Use Vulkan on Windows and Linux, Metal on macOS. Check color space, orientation, synchronization, pacing and teardown. Resize, redock, minimize, change display scale, move between monitors and recreate the view. Verify a known pick target at the center and each edge after every transition. Remove the view and check that its camera and input registrations retire. Reopen it without duplicate draws or actions. Once document commands are available, cycle overlapping hits, adjust the pivot, reparent, undo and restore selection by stable ID after reopen.
4. Give one owner each keyboard, text, pointer or gamepad action. Route protected controls first, then the top modal, focused widget or tool, then the viewport. Confine explicit mouse capture to the active view. Release on Escape, focus loss, modal open, stop or view removal. Reset held input and restore the cursor. Compose text with an IME, cancel and commit edits, navigate by keyboard and open a context menu while a camera key is held. Text editing must never pan the camera or invoke a scene shortcut.
5. Load a small scene, edit and save a property, then start play through the standard platform loader. Move a body through the existing Rust guest and movement ABI v2. Qualify focus and input handoff independently of where Play is presented. Enter while a key is held in authoring, open a Play modal, switch focus and stop while a control is held. Route each action once, clear held input and restore a valid authoring focus target. Reopen and compare canonical authored data before and after play. Apply a selected result only as a deliberate undoable command. Then drive a headless server and two preview clients through the same loader with one reproducible test profile.

Reuse the pinned [Bevy inspector](../../engine/bevy/crates/bevy_inspector/src/lib.rs) for local development inspection where appropriate. Check the debug and clipboard features separately. Keep its automatic overlay and shortcuts out of the standard authoring path. The project inspector follows document permissions and undo rules. For Play, use the [shared diagnostic records](diagnostics.md) to identify the selected client, server or worker. Pausing the editor preview must never pause a live server.

Use an empty project as the first editor template. Opening, previewing and exporting it must work on a machine without Sandbox. Offer Sandbox as an optional package template with explicit dependencies. Keep its tool palette and content outside the editor executable.

### Viewport trial

**EDIT-01** qualifies the native Bevy editor viewport and Feathers interface.
Rendering & UI leads it at stage 2 after N0 and N0-REG, under the
`editor/viewport` subject. R3 requires its pass. See [check order and
owners](delivery.md#qualification-order). Exercise steps 1 through 4 with
a minimal scene, a dock, a tree item, an editable field, a button, a modal
and the viewport. Use fixed test data for the controls. Document editing
and the Play session in step 5 follow separately.

Commit the limits, scene, display, hardware and input script to Git before
the first measurement. The numbers below are proposed starting points that
nobody has measured. Change them only before measuring. Test on Windows
hardware at a native 2560 × 1440 viewport.

| Area | Passes when |
| --- | --- |
| Build | The editor builds and links against the workspace Bevy pin with Feathers on the [Windows target](libraries.md#native-integration) chosen by [D-10](decisions.md). Review notices, lock changes and separate product graphs. |
| Image | Format, color, orientation and size match the same scene in a plain Bevy window within a declared tolerance. No upscaling. |
| Latency | At p95 the viewport adds at most one display refresh over the plain window. |
| Pacing | In a fixed 60 Hz mode with variable refresh off, at least 99% of changes of the displayed Bevy frame are on time, and the distinct frames shown are at least 99% of the refreshes elapsed. Warm use has no stall over 100 ms. |
| Copies | Steady presentation makes no full-frame CPU readback and at most one extra GPU copy. |
| Recovery | 100 cycles of resize, dock, minimize, monitor scale change and viewport recreation show no crash, validation error, leak growth or stale frame. Forced device loss recovers or closes with the document intact. |
| Input | The scripted focus, capture, modal and text entry sequence has no double action, stuck input or camera motion while typing. |
| Accessibility | Windows Narrator reads name, role, value and focus for a button, text field, tree item and panel in the editor accessibility tree. Keyboard navigation remains usable after redocking. |

Compare against a plain Bevy window using the same render settings, scene,
camera path, visible pixel dimensions and hardware. Include a negative
control with a deliberately offset picking rectangle. The edge-pick check
must detect the offset. Separately repeat selection, filtering and docking
with the 10,000-object [iteration workload](#creator-workflows). Report
input latency, frame times and selection stability separately from the
minimal trial. Keep the large-scene run a comparison workload.

A change of the displayed Bevy frame is **on time** when it follows the
previous one by at most the measured refresh period of the declared mode plus
1 ms. A repeated frame therefore counts as late. The time from the start of
the run to the first change, and from the last change to the end, count as
intervals too. Time the frame that is on the
screen, observed from outside the editor, never its present calls. Record the
mode, the measured period and the variable refresh setting.

Every row must pass. A missing measurement leaves the trial open. After a
failure keep the limits as declared, record the failing rows and affected
Bevy systems, fix the cause and rerun until it passes. Keep the record in
`plan/results/EDIT-01.md`, reviewed by someone who did not run the trial.
This trial gives no Linux or macOS verdict.

## First import

Use one original Blender test scene containing a hinged gate, an independently named frame, a moving panel, a textured mesh, a collider, a sensor marker, a pivot, a light and an animated child. Export both a self-contained GLB and glTF with external buffers and textures. Blender supports exporting custom properties as glTF extras. [Blender glTF exporter](https://docs.blender.org/manual/en/4.4/addons/import_export/scene_gltf2.html)

**Proposed contract.** Use a versioned WRECKSHOP namespace in extras or an adjacent recipe for stable IDs, role, pivot, collision, marker, socket, spawn and other authored metadata. Include an explicit mapping for externally authored assets. Keep sources intact. A display name, absolute path, array index or transient Bevy handle cannot provide stable identity. Treat audio as a related asset referenced by ID.

| Input | Reuse | What to add and verify |
| --- | --- | --- |
| glTF and GLB | [Pinned Bevy loader](../../engine/bevy/crates/bevy_gltf/src/loader/mod.rs), scenes, meshes, transforms, lights, skinning and animation support | Verify axes and units once, handedness, winding, node hierarchy, pivots, bounds, clips, markers, missing buffers and required extensions. Compare geometry and IDs across both exports and record the attributes and deformation data required by each primitive. |
| Textures | Bevy image and sampler assets | Check sRGB base color and emissive versus linear normal, occlusion and metallic/roughness data. Test UV sets, alpha, mipmaps and memory limits. Begin with PNG. Check HDR and KTX2 on target hardware. Test JPEG in GLB and external references, with explicit conversion or a clear rejection until supported. |
| Materials | Bevy PBR and typed material handles | Map each supported channel, scale, double-sided and alpha setting. Report unsupported material nodes and extensions. Keep an override on reimport. Compare a reference scene in editor and packaged client. |
| Audio | Bevy audio and spatial emitters | Start with verified Vorbis playback. Associate cues by asset ID. Test playback, loops, volume groups, cancellation, distance and one-shot deduplication. Evaluate creator WAV conversion separately. |
| Colliders and joints | Rapier shapes, sensors, bodies and constraints | Validate primitives and convex shapes first. Reserve triangle meshes for appropriate static geometry. Define explicit scale, offsets, mass, friction, collision groups, anchors and limits. Draw collision overlays and test contact in simulation. A rendered mesh proves only the visual import. |
| Scene metadata | Loaded node, scene, mesh and material extras and shared schemas | Resolve stable references, validate required types, report unknown optional data and reject duplicate IDs or missing targets. Check editor-only markers, spawn points, provider links, namespaces and realm-specific output. |

Use an explicit source → normalized asset → platform cook → package pipeline shared with the CLI. Record importer version, source digest, dependency closure, conversion settings, bounds, origin and notices. Separate gameplay identity from platform-specific presentation bytes. Stage changes and revalidate references before replacing an eligible result. Preserve the prior working asset on a failed import. Preview and export from clean inputs with no project plugin installed.

**Texture previews.** The stock asset preview shows color space, alpha and
selected mip for ordinary textures. For volume textures it selects a slice
and shows its bounds. For layered and array images it selects one layer
without exposing unrelated ones. Compare each against known texel values.
S3 checks these previews.

Downloaded and third-party sources are untrusted input. Import and cook
workers follow the [ISO-01](delivery.md#qualification-order) containment
requirement before admitting third-party content.

**Planned data admission checks.** Define versioned package-creatable component
and field sets for each realm. Scene, prefab, restore and guest paths must
apply the same ownership, authorization and resource ceilings when requesting
equivalent runtime effects. Internal Bevy type registration grants no package
access. Keep editor document privileges separate from runtime authority.
Daybreak reviews this boundary with the owning asset and runtime modules.

For each applicable path, load an approved prefab with a permitted transform
and compare its result with the equivalent authorized guest operation. Then
include a disallowed component or protected field in an otherwise valid
fixture. Require a named refusal before activation or mutation, unchanged
protected and peer state, and a successful valid control afterward. Repeat
with a content-only package in preview and packaged play. Record each path's
own evidence; successful parsing alone leaves authorization unverified.

**Pass condition.** Move and rename the mesh in Blender, export again, change one texture and remove a referenced marker. Show the minimal changed set and the broken reference. Fix the marker, keep local overrides, reopen, undo, build twice and compare manifests. Move the project to another root and verify the editor and CLI still resolve the same asset IDs and relative references. On Windows x64, run import, cook and headless simulation without a renderer, then load the cooked gate graphically on hardware. Repeat these checks during Linux launch qualification and the Apple silicon follow-up. Native `.blend`, direct FBX and arbitrary Blender node graph conversion require separate evidence and follow the first pipeline.

**Required attributes and deformation.** Inventory required extensions and vertex attributes by primitive. Include positions, normals, tangents, UV and color sets where consumed, joint indices and weights, bind poses, named morph targets and their animation channels. Compare the source, normalized data and target cook. Animate a skinned mesh with a named morph target and compare its deformed pose in the editor and installed client. Drop that required target from an otherwise usable cook. Identify the mesh, target and failing stage, retain the last usable revision and block publication of the failed candidate. Restore the target and verify the next cook and preview agree.

**Independent asset releases.** Install a map that refers to a separately
versioned prefab, material and Wasm gameplay provider on a clean machine.
Record each exact dependency and cook variant. Remove a required release,
then break a stable reference and attempt an incompatible update. Identify
the missing owner and field in each case. Keep the last playable composition
intact. Restore it and compare the map, overrides and gameplay with a clean
installation using the same versions.

Cooks are isolated and deterministic. A required conflict fails publication with
source diagnostics. Show renamed, reordered and ambiguous sub-assets before
reimport, and mark the last good output stale.

## Authoring and tools

- **Editing workflows.** A no-code connection is data linking a typed event to a typed action backed by an existing Wasm guest. The standard loader resolves the provider through the selected project graph. The connection format supplies no native gameplay interpreter. Validate payloads and show the receiving package, scope and failure reason. Edit animation clips, transitions, markers, materials and shader parameters with a live preview and an undoable change. Test text composition, keyboard navigation, localization and display scaling in the editor as well as the game.
- **Play and recovery.** Keep edit undo, saved project revisions, package profiles and in-game undo independent. Start the standard loader with the disposable snapshot and the resolved project. For qualification launch a fresh, unmodified game build with that same project. Compare the guest artifacts and ABI, loader path and observable results across preview, client and server. A stopped or failed session cannot silently rewrite the authored scene.
- **Scenes and prefabs.** Use Bevy composition and test [world serialization](../../engine/bevy/crates/bevy_world_serialization) against a bounded set of editable components. Keep an explicit versioned authored model with stable IDs. Support nested prefabs, variants, local and world gizmos, multi-edit, snapping, bookmarks, reparenting, contextual editing, selective apply and revert. Preserve intentional overrides. Show effects on closed scenes, orphaned values and inbound references before a multi-file operation. Recover interrupted writes and detect concurrent disk edits.
- **World scale.** Group persistent state by world and cell. Plan streaming by simulation readiness, dependencies and interest. Preserve cross-cell references, joints, dormant state and stable IDs. Test leave, return, late join, cell handoff and missing content. Never load a save as a raw dump of editor or Bevy process state.
- **Shared CLI.** Provide templates for blank games, Sandbox modes, tools, libraries, services, maps and content packs. Plan create, check, cook, test, run, pack, profile, migrate, diagnose, restore and publish preview through one project model. These are planned operations. Only the [documented launcher commands](../../README.md#windows-x64) exist today. Produce matching manifests, diagnostics and noninteractive outcomes. Support external editing, completion, source mapping and breakpoints when symbols permit.
- **Testing and inspection.** Collect [WRECKSHOP diagnostic records](diagnostics.md) in native services and expose typed inspection, debugging and profiling operations to optional Wasm views. Show the live package graph, resolved dependencies, enabled and failed instances, effective settings and profiles, role and scope. Show selected entities, value origins, owning packages, pending commands and refusals. From a slow frame or tick, follow the timing sample to its operation, matching addon instance and source location when available. Mark unknown or unavailable trace data explicitly. Correlate server, worker and client observations by session and tick. Include a correction trace, a busy frame and a source-linked import error. Keep private symbols out of normal exports.
- **Integrated Git.** Plan an optional editor view over Git for local creation and clone, status, stage and unstage, commit, branches, diff, history, stash and restore, remote management, fetch, pull, push, merge, revert and recovery. Use a three-way merge by stable ID that preserves ordering and independent field edits. Require explicit choices for conflicting values, delete-versus-edit, ambiguous moves and binary mismatches. Revalidate before writing. Detect LFS and locking availability. Protect unsaved changes. Exercise Windows/Linux edits, offline work and a lost remote. An untrusted project opens without repository commands, hooks, builds or editor tool activation.
- **Editor extensions.** Preserve creator-built commands, panels, inspectors, diagnostics, gizmos and import workflows through the [Wasm editor tool exercise](#creator-workflows). Discover metadata without starting a guest. Require explicit local selection and activation for the exact project and build, renewed on change. Keep manual install, direct sharing, disable, safe startup and recovery. Keep tool discovery and execution in authoring. Stock Play, clients and servers load the authored result through the usual project graph and gameplay ABI.
- **Publishing.** Preview exact contents, version, dependencies, permissions, [age rating](packages.md#age-ratings), target listing and changes. Share build and validation logic with local export and the [Workshop flow](packages.md#distribution). Keep a dry run separate from an explicit publish action.

Reject recursive nested prefabs, and never let an adjacent legacy file control
startup. Keep the authoring SDK and built-in Git out of player builds. Optional
LFS never loads a project automatically.

## Game UI and shader assets

Game menus, HUDs, tools and interactive 3D panels use Bevy UI. Support code-driven construction and optional data-only layouts against the same checked widgets. Test localized text, font fallback, scaling, clipping, accessible labels, keyboard and controller navigation, pointer capture and world hit coordinates on moving surfaces. Allow authorized replacement of a full game HUD or menu. Keep platform consent, recovery, microphone and moderation controls visible and independently operable. A visual effect never acquires input authority.

Rendering & UI owns widgets, world panels, camera rendering and shader
paths. Client owns player input, camera behavior and the UI-01 journeys.
String catalogs and fallback follow [localization](packages.md#localization).
Launch in English with every string ready for translation
([D-16](decisions.md)).

Color pickers and masks in either UI system must show correct gradients,
shape masks, clipping and selection feedback. Check sampled colors against
the chosen value and operate the picker by keyboard. S3 checks them.

**Addon-built UI and camera.** For UI-01, install an independently authored Wasm addon in a blank experience. Use the [creator API](creator-api.md) to replace the full game menu, its handlers and HUD, and drive a moving world panel. Build the same inventory in guest code and as a data layout. Compare keyed updates, focus, the accessibility tree, event identity and visible output. Rebind an action and trigger it once each through the prompt, panel and menu. Switch between a gameplay camera and a temporary view, then pick against the displayed frame after a cut or resize. Removing the addon must retire its handlers, views and capture and restore the eligible camera and UI. Run the [SDK tests](sdk-tests.md) in editor play and installed clients on each desktop target at its release gate.

Closing a focused tool panel releases capture and restores rebound actions
without firing them.

### Shader assets

Use [package-local WESL source](../../sdk/shaders/README.md) and Bevy's existing shader and render paths. Keep Bevy's own shaders intact. A package may supply a shader alone or alongside Wasm. Avoid embedding publisher GPU binaries, introducing a second renderer or requiring a gameplay runtime to preview materials.

**Importable engine modules.** Creator WESL may import only the pack's own
modules, declared public provider releases and the Bevy modules on a planned
allowlist. Rendering & UI owns the list, Shared versions it with the shader
profile and Daybreak reviews every exposed binding. Keep it under
[shader guidance](../../sdk/shaders/README.md) in Git, by exact module path.
Start empty. Add a module when a shader family needs it, with a fixture that
compiles it. Reject any other engine import and name it. Each pack records
the list version it was cooked against.

An engine upgrade recompiles the retained fixtures against every listed
module. A removed or incompatibly changed module requires a new list
version and a migration or a named refusal for each affected pack. Keep the
previous playable selection intact. Verify this under COMPAT-01.

Carry the editable WESL source and dependency closure in the pack. Plan an isolated cook and validation step for creator assets. Keep pipeline creation and GPU work in the trusted Bevy renderer. Require native main-scene resolution in gameplay and editor previews. Exclude upscaling, reconstructed lower-resolution scenes and generated frames. No project, UI or export setting may enable them. Compare the actual scene and output extent again after resizing. Smaller auxiliary shadow or bloom buffers are allowed.

1. Declare stable asset IDs, source dependencies, stages, entry points, variants, typed parameters, device features, resources, read/write sets and budgets. Resolve imports from the pinned dependency closure. Preview, cook and load through the same policy.
2. Validate normalized sources, layouts, allowed access, bounded work and the pass graph before admitting a pipeline. Check device support, overlapping writes, history dependencies and combined allocations. The host controls resource creation, device generations and submission. A headless server can check package requirements independently of a graphical client's pipeline result.
3. Provide typed material updates, effect selection, bounded compute requests, cancellation and small asynchronous results where permitted. Keep other packages' private data, hidden state and platform overlays outside accessible resources. No client GPU result can decide authoritative hits, ownership or rewards.
4. Cover spatial materials and shadows, UI and world panels, sky and fog, particles, post-processing and compute. Measure per-variant compilation, memory, dispatch and frame cost. Compare native-resolution reference scenes on Vulkan and Metal with declared tolerances, including motion, resize and device loss. Distinguish baseline lighting from optional Solari trials.
5. Scope generated caches by package, exact source closure, engine, compiler, policy, layout, device and driver. Compare cold, warm and process-restart paths. Test stale variants, a cache clear during compilation, changed grants and device recreation. Reject a failed required effect with an actionable reason. Offer an explicit stock option only where the effect is optional. Preserve platform recovery controls.

See [S0–S6](acceptance.md#graphics) for release evidence. The movement ABI has no shader operations. New calls require their own contract and tests.

## Creator workflows

The first viewport proves rendering and input routing. Step 5 verifies Play isolation. The release editor must also complete these workflows from a clean installation. Use the [SDK exercises](acceptance.md#creator-exercises) as small, independent projects. Exercise every language through the real guest path.

| Creator action | Result to verify |
| --- | --- |
| Start a project | Pin editor, SDK, document formats and target templates. Support side-by-side installs, offline repair, explicit project upgrade and an affected-project preview before removing a version. Removing a recent-project shortcut leaves the project intact. |
| Assemble an interaction | Wire a trigger to an existing Wasm door, pickup, sound or spawn action using typed data. Show payload, receiver, side, order, delay, repetition and cancellation. Validate at cook and again at use. Report cycles and broken links at the responsible field. For CREATOR-02 remove the required provider. The interaction cannot dispatch, the diagnostic identifies the missing provider, and unrelated tools remain usable. Restore the provider and verify one dispatch. |
| Change a prefab | Edit in context, selectively apply, revert or unpack an instance. Preserve world placement and stable IDs. Compare closed scenes, external references and ordered children. Recover from interrupted writes without losing unrelated edits. |
| Test locally | Start one isolated server and two fresh clients through the standard loader from one profile. Reproduce through the CLI. Show process, player, package, tick, order of modifiers and the actual correction. Follow a failed request back to its source when symbols are available. Report an unknown cause when the trace is incomplete. |
| Iterate | Run the compatible preview reload and failure checks below. Restart the preview group for incompatible state. Installed play always restarts. |
| Share the result | For each language use a clean installed SDK to create a blank mode and tool. Inspect a refusal, run two clients, diagnose a correction, profile a busy frame, pack a map and service and install in a second profile. Compare editor and CLI manifests, dependencies, errors and tool-free gameplay. |

**Animation, rig and graph views.** Optional first-party animation tools use
the public editor operations. Each case below is checked under S3.

| View | Result to verify |
| --- | --- |
| Animation timeline | Preview, scrub and step inside the viewport. The pose at each time matches Play. |
| Skeleton guides | Guides and selected joints follow the animated pose. |
| Chain and two-bone IK | Visualization follows current joints and survives undo. Targets, bends and picking stay correct under scaled parents. |
| Spring bones | Guides and joint limits update when the limits change during preview. |
| Non-shader graphs | Pan, zoom, connect, disconnect and undo keep node identity and layout. Keyboard commands cover each action. |

**Compatible preview reload.** Bind the guest artifacts, cooked assets and render variants to one preview revision. Prepare the complete replacement before switching the server and both clients at an agreed tick. Resume presentation once each client can display the matching revision. Preserve compatible state through declared records and resolve fresh handles and subscriptions. Change a handler and a WESL import while a countdown and an accepted request are pending. Verify the remaining countdown, one committed effect, one current handler and subscription per active instance, and one revision across gameplay and displayed frames. Inject a candidate failure with work in flight. Keep the previous coherent preview marked stale, discard candidate callbacks and preserve unsaved edits. Use this case for PLAY-05.

**Wasm editor tool exercise (TOOL-02).** Use the installed editor SDK to build an independent C++ tool as Wasm. The editor host runs it through the common public C ABI with the editor-only operations. Define typed values, document revisions, handle lifetimes, cancellation and structured errors. The tool can add a command, panel, inspector and gizmo, request undoable edits, orchestrate supported imports and inspect typed project and Play diagnostics. The built-in editor owns the underlying Bevy services. The tool observes a WRECKSHOP project and diagnostic records. Its current selection or document handle cannot become a live gameplay handle.

1. **Create** from the shipped editor tool template in a clean SDK installation. Add a command, dockable panel, inspector, viewport gizmo and import action. Add assertions inside the guest for the returned edit outcome, undo result and diagnostic identity. Build the Wasm artifact only on the author's action and keep the discovery manifest inert.
2. **Install** the same Wasm tool from a folder and then an archive on a second supported desktop. Show publisher, tool identity, ABI version, requested scope, license, dependencies and exact contents. Distinguish missing, disabled, incompatible, changed and blocked. Reject ambiguous paths, conflicting names and install hooks. A copied setting, signature, repository clone or collection subscription never grants permission.
3. **Enable** by explicit local selection and activation of the exact project, tool and dependency set. Use the gizmo to edit a nested instance, undo, then make a different edit and save. Import and reimport an asset and verify that a local override and the edited scene survive. Start Play through the standard loader. In the tool's panel, follow a recorded slow sample to the matching addon instance, operation and source when available. Require the in-guest assertions to pass. Independently observe the visible edit, undo, asset and trace in the editor, and compare with the live session and headless server observations. Verify unchanged stock gameplay operations and imports.
4. **Disable** while a task is pending. Stop callbacks, retire tool handles, panels and outstanding requests, and preserve unsaved work and undo history. Verify disabled startup and safe mode. Reenable with saved settings and fresh handles and confirm one callback per action. Test revoked activation, a missing dependency and an incompatible tool ABI. On a second stock installation with no tool installed, open and edit the standard output, recook, export and play. Compare identical saved inputs in preview, client, standalone, listen and dedicated play. Verify editor operations are unavailable in gameplay contexts and editor tool packages are absent from clean and incremental exports, upgrades and joins. Record tool lifecycle and guest assertions separately from authoring and runtime observations. Exercise a representative bundled first-party tool through the same operations, including disable and reenable, and check that its output has the same stock workflow.

**Git exercise.** Use two workstations and verify local edits while offline. Open an untrusted clone without even an automatic status command. Use the approved Git integration and ordinary OS credential storage. Show changed IDs and fields, excluded caches, personal settings, staged state, divergence and unavailable Git, LFS or locking support. Review the effect of branch, discard, merge and restore operations on unsaved files. Preserve a recovery point. Merge different fields, resolve an ambiguous move, recover a discarded binary, cancel a dirty switch and interrupt a remote operation. No automatic force push, destructive rewrite or silent data conversion. External actions have their own confirmation and recovery outside document undo.

**Whole editor check.** Inventory every view, including paths created only on demand. Cover new and existing projects, windows, menus, popups, themes, hierarchy, Inspector, docks, importer options, viewport, animation, shader text, debugging, settings, accessibility, preview, save, export, Workshop, Git, tool approval, contributed panels, recovery, safe mode and errors. Name each owner and test. Record a separate result on every OS due for release. Keep the three [UI workloads](acceptance.md#gameplay-editor-and-services) independent.

- Update, filter and drag inside a scrolling inventory. Preserve selection, tooltip, keyboard and controller behavior across a modal. Prevent click-through.
- Interact with a moving world panel using the displayed frame. Use [Bevy's ray-to-UV example](../../engine/bevy/examples/ui/render_ui_to_texture.rs#L155) for texture-backed pointer input. Cut the camera and reverse a cell crossing during a drag. Preserve the correct target and focus or cancel capture on occlusion, removal or focus loss. Visible geometry cannot make a cell simulation-ready.
- Trigger the same action from a nearby prompt, the moving panel and a menu. Compare the confirmed result and count one dispatch per invocation. Dismiss a modal or remove the target and verify one remaining input context.
- Multi-edit in the Inspector, compose localized text, move between displays, dock, undock, undo and redo. Preserve pending edits, selection, scale, shortcuts and layout. Provide dock and move commands where dragging is unavailable.

For the game and editor independently, inspect the live accessibility tree with narration enabled. Compare labels, values, focus and state changes with the visible view. Test missing or failed accessibility support, predictable keyboard and controller order, nested modal return, contrast, cues independent of color, reduced motion, RTL, mixed scripts, plurals, IME, grapheme selection, justified text, soft hyphens, clipboard restrictions and missing glyphs. Confirm protected prompts stay reachable.

**Iteration trials.** Time clean setup to first movement and warm source save to first observed change. Separate compiler acquisition, build, admission and preview. Compare a handler edit, a schema edit and a failed reload. Try 50 components, a theme switch, 5,000 assets, 10,000 scene objects and reimport during editing. Record first usable frame, stalls, lost focus, unfinished undo and any error without a remedy. These are comparison workloads.

Compare one panel drawn on screen, directly in the world and through a texture.
A label never reveals a hidden actor. Keep panel focus while cells load, and keep
irreversible actions out of undo history.

## Visual quality

Use the pinned Bevy renderer and its native backend. Compare original reference scenes for a stylized and a realistic material, the gate, animated drone, changing weather and a moving world panel. Capture a nonempty scene and a moving sequence with world revision, camera, input, transforms, quality settings, program, pipeline, device and driver. Match color, alpha, orientation, depth, motion, lighting, shadows, instance poses and hit positions. Set tolerances before capture. Compare exact integer and layout results exactly. Record first-use stalls separately from warm frames.

Verify mesh bounds, LOD, instance data, sampler limits, color spaces, texture residency and material versions. Distinguish texture mips from world-cell streaming. Evaluate SDR transforms, AgX, HDR display, cached shadows, streamed geometry and optional Solari features independently on qualified hardware. Mark missing effects explicitly. Match native dimensions after minimize, resize, restore and device recreation. Only retire a resource once its readers and previous GPU work have finished or the lost device has been safely torn down.

**Reference effects.** Keep a reference case for each capability Bevy
implements and record every replacement or visible gap:

- area lights, clustered lighting, vertex lighting, normal precision and
  reflectance;
- probes, indirect light, sky, volumetric and voxel fog, and distance fields
  under a changing environment;
- shadow frustum edges, contact shadows, reflections with roughness, cube and
  octahedral maps, and hierarchical depth around thin objects;
- ambient and indirect occlusion, specular and subsurface composition,
  temporal resolve, anti-aliasing edges and tone mapping;
- blur, depth of field, bokeh, luminance reduction, motion vectors and
  disocclusion;
- skinned and instanced poses across frames, decals, particle simulation,
  trails, deterministic transparency sorting and culling;
- bicubic filtering, blits, canvas blending, signed-distance masks and UI
  clipping and occlusion.

Cover a camera cut while lights and streamed content change. Use the drone
material from packaged WESL with native and guest compute fixtures. Optional
variable-rate shading must keep native dimensions. XR visibility masks and
composition layers wait until XR is an approved target.

Try 100,000 virtual rows and 300 moving labels separately from mandatory UI checks. Reorder a focused row, switch languages during composition, resize repeatedly and inspect the first restored frame. Measure shaping, layout, input latency, draw count, retained state and cleanup. Preserve the [performance method](acceptance.md#performance-method) for actual game workloads.

Trial a 5,000-visible-element rebuild under 2 ms of CPU. It is a trial, not a
gate.

### Accessible first session

Client owns the packaged keyboard and screen-reader journey for UI-01.
From a clean install, open the launcher offline, pick a profile, reach
play, return to the menu, cancel a failed network join and resume the
local game after restart. On the first successful hosted join, find the
session, hear its name and join status, reach playable controls and perform
one confirmed action. Interrupt the connection, reconnect to the same
session and verify narration and focus move from status to the usable
controls once the current world is ready. Check the focus order, names,
errors and recovery actions in the launcher and the standalone menu. Test
the same result with controller focus where supported. Capture actual
narration on each target.

During Linux launch qualification, verify the [Unix AccessKit backend](../../engine/bevy/crates/bevy_winit/Cargo.toml#L16)
for the game and editor separately. Inspect the resolved `accesskit_unix` feature and test the
installed accessibility service. Its [workspace feature list](../../Cargo.toml)
does not explicitly request it. Record each product's accessibility tree independently.
A visible label, TTS playback or an accessibility dependency alone cannot
satisfy this check.

## Pipeline checks

Start from [Bevy's WESL source and compilation route](libraries.md#shader-source-and-compilation). The author edits one WESL source. Keep generated WGSL internal. Support highlighting, completion, source diagnostics and material preview. Decline publisher binaries and visual shader graphs or conversion aliases. This leaves non-shader graph and connection tools available.

1. **Resolve.** Identify the immutable package, source index, imports, asset IDs, variants, entry points and device profile. Permit source-only packages and shared public providers. Verify a highlight material without loading any gameplay, including when only the server has private code.
2. **Check the final program.** Bound input, compile work and expansion. Require final stage, layout, operation and resource verification after specialization. Reject any required case that cannot be checked. Host policy sets ceilings independently of compiler success. Require Daybreak review for the untrusted boundary. No creator compiler or worker owns the live device.
   Run preview, thumbnail, cook and launch validation in an isolated,
   bounded, source-only environment with pinned inputs and package-local
   scratch, without ambient services, host access or scripts. Block the
   operation where that boundary is unavailable. Its containment follows
   [ISO-01](delivery.md#qualification-order).
   Validate the final program with a validator independent of the WESL
   compiler that produced it. Bind the result to that program, target,
   policy and tool set, and match entries, stage interfaces, layouts,
   resources, constants and workgroups. Compilation alone admits nothing. A
   family stays unadmitted until its matched tool set qualifies.
3. **Reserve and submit.** Bevy owns the render graph. Verify initialized views, pass order, writes, aliases, per-view histories and aggregate memory, draws, dispatches and results. Check effective grants before submission. Keep protected overlays and their input outside all creator surfaces and history. Return only small authorized typed results asynchronously after checking every contributing input.
4. **Invalidate and recover.** Distinguish package program keys from driver-specific pipelines. Serialize publication by key and generation. Cancel queued work after revocation and discard obsolete results without premature resource reuse. Verify device loss, owner change and cache clear during compilation and submission. Do not wait indefinitely for a lost device. Requalify and issue new handles.
   Reject a cached validation result made by another validator, version or
   policy and validate again. For every family test boundary features,
   rejected capabilities, specialized and optimized variants and
   wrong-validator cache entries.
5. **Compare.** Use the same pinned WESL and assets in clean offline and incremental editor and CLI cooks. Change one shared import and compare invalidated entries, manifests and source-linked errors. Give parser tests, CPU cache concurrency, Linux race instrumentation and physical GPU results distinct verdicts. Defer Linux CPU and race checks to Linux qualification, where they run without Vulkan. Retain separate device checks for every graphical target.

**Source envelope.** Planned rules for shader assets:

- Require readable WESL and a closed, licensed source graph. Gameplay sources
  and symbols stay optional. Reject remote or machine-local inputs, supplied
  binaries, supplied caches and compiler extensions. Rebuild with stock tools
  and no author plugins.
- Give each shader one declared asset and each source file a unique logical
  ID, normalized relative name, UTF-8 bytes, exact length and digest. Reject
  aliases, links, escaping paths and ambient lookup.
- Version the asset index. Bound byte counts, records, nesting and lengths
  before allocation. Reject overlapping, ambiguous or excess ranges.
- Declare family, capability class and layout version with each identity.
  Type every parameter's default and range, and every resource's format,
  dimensions, access, sampling, attachment ownership, ordering, dispatch
  limit, slot and optional result schema.
- Name an external provider by exact public release, shader ID, layout
  version and preset. Copy nothing implicitly.
- Reject a missing, ambiguous, undeclared or malformed shader asset even when
  the gameplay is valid. Inspect without running a guest or hook. Check other
  module sections and imports under Wasm policy.
- Record source and artifact digests outside the payload. Hash the final
  packaged bytes and validate again after a toolchain change.
- A source-only pack follows the same admission and cache rules with no
  empty Wasm file. Public client assets ship without private server modules.

**Admission limits.** The host selects profile, entry, flags and
specializations. Set mandatory source, compiled, concurrent, permutation,
path, texture, memory, dispatch, frame and result limits for each device
class. Also bound import expansion, variants, elapsed time, CPU, messages and
output. Intersect every ceiling and reject overflow or a missing limit.
Compare declared, reflected and measured use and layouts. Hold bounds on
every path after specialization, allow only authorized indexing and keep
device protections on. Reject unknown effects, unbounded expansion and
undeclared access. A lost compiler worker fails the request.

| Family | Also required |
| --- | --- |
| Spatial materials and shadows | Check deformation, lighting, decals, transparency, depth and shadows against owned instances, vertex layout, bounds and draw limits. |
| UI and world panels | Check clipping, color and ownership for menus, masks, HUD and panels. Only the winning effect draws and its provider gains no input rights. |
| Sky and fog | Bound surfaces, volumes, samples, updates and memory, including weather. Keep lighting stable across transitions. |
| Particles | Cap spawning, emitter capacity, trails, collision effects, dispatch, memory and indirect draws. Visual results never change authoritative physics. |
| Post-processing | Declare color, depth, motion and history inputs per view. Reject cycles, hidden surfaces and cross-view leaks. |
| Compute | Check every accessible resource, workgroup size, dispatch product, pass total, indirect work and combined limit before recording. Cover cancellation and exhaustion. |

**Operations and results.** All nine adapters offer the same operations
with scoped handles and typed errors. No guest receives descriptors,
pointers, raw live compilation or unrestricted frames. Resolve the exact
provider, ID, parameter layout, policy and device generation, and reject
stale or foreign references. Check material types, finite ranges, array
sizes, ownership and schema, then apply an update at a known frame boundary.
Publish typed resource and effect slots. Allow ordered, authorized visibility
and HUD replacements under experience and server ceilings, with conflict and
support notices. Expire the replaced effect's draw state and leave events and
hidden state separate.

Read back only an approved typed subset of the caller's own outputs, with
limits on length, outstanding requests, bytes and rate. Complete or cancel
each request once and return typed copies with request and generation IDs.
Require disclosure permission across every contributing resource and history.
Exclude hidden, foreign, protected, ambiguous and uninitialized inputs, and
check scope and aggregate limits again at completion.

**Renderer obligations.** Only trusted renderer systems use a final program
and submit GPU work.

- Create pipelines after device, format, policy and artifact checks. Issue
  handles bound to owner, world, device and policy generation. Activate only
  a complete validated candidate.
- Verify initialization, aliases, histories, hazards and total reservations.
  Isolate transient reuse, double-buffer prior frames and reject cycles.
- Recheck grants and cost at submission. Measure memory, time, draws,
  amplification, dispatch and results per package and combined. Record the
  risks of non-preemption and drivers.
- On revocation cancel queued work, retire submitted work under its original
  owner and drop late results. Test it during recording, submission and
  delivery.
- Draw protected exit, disconnect, consent, voice, moderation, support and
  recovery surfaces last. Exclude them from creator captures, histories,
  passes and results. Grant editor preview, interaction and rendering
  separately.
- Key a program by source closure, variant, layout, tool set, policy,
  transformations and features. Key a device pipeline by final digest,
  layouts, hardware and driver. Never reuse across packages or incompatible
  keys. A change to one package leaves other packages' caches alone.
- Only the host publishes cache entries, atomically and within bounds, after
  checking provenance, identity, size, rights and final validation. In doubt
  rebuild from verified source. Reject supplied driver data and changed
  entries. A profile clear drops its own references, invalidates generations
  and drains readers and fences. Derived bytes never enter a release, save,
  hash or backup.
- A failing effect is revoked and blocks the failing package or join while
  eligible save pairs keep acknowledged progress. Isolate repeated loss by
  device. Protected recovery UI shows the redacted identity, reason and limit.
  See [activation and recovery](packages.md#activation-and-recovery).

**Fixtures and records.** Keep valid, invalid and diagnostic WESL fixtures,
including a common import, a bounded compute entry and a paired vertex and
fragment program. Check final Bevy pipeline assembly apart from front-end
tests, and recheck include identity, workgroups and stage interfaces after
specialization and cache reuse. Test default materials, textures and
resources, and the diagnostic for each missing or unavailable one. Material
schemas stay compatible across editor, client and headless checks. Material
previews follow the exported layout and update on change. Editor shader
tooling runs the same pinned WESL checks as export and reports source
locations. Audit internal and public routes for unexpected compilation or
bytecode loading.

Record each result's pass, stage, variant, specializations, producer,
profile, source digests and closure, layout, reference, device, driver,
timing and outcome, with the compiler, validator and grammar versions.
Require exact integer and ABI values and tolerances set in advance for images
and floats. Cover motion over time, resize, pause, device loss and a cold
cache. Reconcile the S0 inventory with build records and live pipelines. Give
every retained specialization its own S5 result and flag any unobserved
route.

**Module identity.** The [pinned Bevy cache](../../engine/bevy/crates/bevy_shader/src/shader_cache.rs#L408)
can replace a registration at the same WESL path. Map local module names
to renderer identities scoped by the resolved package, version and canonical
source path. Preserve the original path in diagnostics. Install two packages
that both import `common.wesl`. Edit one import, rebuild and restart.
Only its dependents may change. Shared public imports must resolve to
their declared release and content identity.

**Asset-only hosts and compute results.** For S4, name the platform slot or
pass consuming each source-only fixture. Exercise a mesh material, UI or
world-panel effect, sky and fog, particle emitter, post-process view and a
compute pass. Use a stock scene, preset or renderer test driver to bind and
execute the asset-only cases. Record a visible result or a known compute
output and verify the source pack starts zero guest instances. Separately
pair the same source with a standard guest fixture. Have the guest request
the compute pass through the [creator API](creator-api.md), receive one
typed result by ticket and display it. Compare it with the stock driver
result. Repeat with cancellation or device recreation and verify a single
terminal outcome, no obsolete result and unchanged authoritative state.

Repeat one source-only effect in a stock installed scripted game. Install the
pack as a separate release, select it through the ordinary profile and let
the standard loader resolve the declared release and public shader or preset
ID. Request the effect through the public ABI. Compare preview and installed
output under the same settings and reference tolerances. Match the pack
release, shader ID and resolved source closure identity. Verify the pack still
starts zero guests while the game runs its own scripted guest.

**Baking and compression.** The [Bevy lightmap path](../../engine/bevy/crates/bevy_pbr/src/lightmap/mod.rs)
consumes external bakes. Start with a Blender-baked scene. Verify UV sets,
exposure, seams and matching editor and installed client output. Change a
light, rebake and compare invalidated dependencies in clean and incremental
cooks. For each retained texture format compare decoded color channels,
alpha, normal data, mip levels and HDR range where applicable. Check the
actual fallback on devices without the preferred format. Include BC1, BC4,
BC6H, RGB to RGBA conversion and alpha edges where those formats are
approved, and inspect the generated compression output in a clean cook.
Compare baked area lighting and seam blending between compute and raster
paths with matching UVs and exposure.

Classify actual Bevy variants from build records and observed requests before claiming parity.
