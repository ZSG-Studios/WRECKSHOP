# Standalone editor and content pipeline

[Plan](README.md) · [Editor root](../../editor/README.md) · [Runtime](runtime.md) · [Delivery](packages.md) · [Acceptance](acceptance.md)

**Confirmed in voice mode.** Ship a standalone native Rust editor. GPUI Community Edition owns the desktop application and its interface. Bevy crates own viewport rendering and gameplay input. Use Bevy UI for the running game. Leave SDL3 out. Target Windows and Linux first, then Apple silicon macOS. There is no editor executable yet.

## Authoring and play boundary

The editor uses Bevy directly for authoring viewport features such as camera navigation, picking, gizmos and material previews. These features work on authored data. Play mode starts a separate session from a disposable snapshot through the standard Rust platform loader. That loader is the sole gameplay integration with Bevy and its libraries. Editor play, clients and servers use the same versioned public C ABI and Wasm guest path for all executable experience, mode and addon logic, including Sandbox and all first-party projects. Data, assets and WESL remain separate non-gameplay payloads. See the [Wasm gameplay boundary](core.md#wasm-gameplay-boundary).

When an authored feature needs a gameplay operation, define its bindings, assign one modular Rust owner, prove the operation through an existing Bevy plugin or a thin adapter, and expose it through the public Wasm C ABI. Reuse one independently removable implementation across consumers. Pure authoring functions can stay in editor modules without a gameplay plugin. Keep movement ABI v2 unchanged.

## Editor modules

Keep startup thin. Implement only the modules needed by a working feature. Keep editor dependencies out of client, server, worker and shipped game packages. Use the same small subject names for source, tooling, tests and validation.

| Planned folder and run subject | Owner | First independent test |
| --- | --- | --- |
| `editor/interface/` | GPUI window, docking, menus, scene tree, inspectors, text fields and accessible navigation | Dock, move and restore a panel. A modal takes priority over the viewport and returns focus to the correct field. |
| `editor/viewport/` | Bevy render target, camera, overlays, picking, gizmos, previews and render timings | Resize at different display scales, pick the same object and check pixel coordinates after docking. |
| `editor/input/` | Focus, pointer capture, shortcuts and translation to Bevy input | Hold movement, click a number field, type, switch windows and return. No stuck movement or double action. |
| `editor/scene/` | Authored scene, selection by stable ID, edit transactions, undo, redo and recovery | Change a transform from both inspector and gizmo. Undo each edit once and reopen the saved result. |
| `editor/assets/` | Source browser, previews, import recipes, dependencies and reimport reports | Reimport a renamed mesh without breaking an overridden material or duplicating its collider. |
| `editor/play/` | Disposable project snapshot, standard platform session, local server, test clients, diagnostic links and play/stop | Run a guest through the standard loader, stop and reopen. Authored state remains unchanged except for edits explicitly applied through a transaction. |

Keep runtime schemas and reusable asset rules in the shared platform or SDK. Editor controls call those same interfaces. Test actual experience compositions under their own subject. Keep `editor/viewport/` validation distinct from `engine/bevy/core/`. A sample editor trace is `.data/logs/editor/viewport/2026-12-27_15-10-00-focus/` with matching testing and validation folders. Follow the [common retention policy](../organization.md#run-history).

## First viewport

Use Windows hardware for this phase. Linux follows with CPU-side document, import and input-routing tests that can run headlessly. Qualify the Linux viewport later on actual hardware before release, then the Apple silicon viewport for its required follow-up. Defer all non-Windows graphics testing for now.

1. Pin and review [GPUI Community Edition](https://github.com/gpui-ce/gpui-ce) for the editor target. Check toolchain compatibility, platform dependencies, notices and the locked dependency graph. Keep one desktop event loop. Route only the active viewport's events into Bevy input resources.
2. Prototype an embedded view with a Bevy camera and an off-screen render target, starting from [Bevy's render-to-texture example](../../engine/bevy/examples/3d/render_to_texture.rs). Determine how to present that output in GPUI on each OS. Verify device ownership, formats, color space, synchronization, window scaling, frame pacing and teardown. Do not assume GPUI can import a Bevy texture directly. Record copies and latency. A diagnostic CPU copy is insufficient evidence for production performance.
3. Use Vulkan for the Bevy viewport on Windows and Linux, Metal on macOS. Identify the desktop compositor separately. Test resizing, docking, minimization, high DPI, moving monitors, device recovery and viewport recreation. Avoid a hidden second application window for normal authoring. In the same view, cycle overlapping hits, adjust the pivot, reparent, undo and restore selection by stable ID after reopen.
4. Give one owner each keyboard, text, pointer or gamepad action. Mouse capture is explicit and confined to the active view. Release on Escape, focus loss, modal open, stop or view removal. Reset held input, restore the cursor and verify text entry never pans the camera.
5. Load a small scene, edit and save a property, then start play through the standard platform loader. Move a body through the existing Rust guest and movement ABI v2. Stop and reopen. Check the saved edit and compare canonical authored data before and after play. Apply a selected result only as a deliberate undoable command. Then drive a headless server and two preview clients through the same loader with one reproducible test profile.

The unresolved engineering question is the cost and reliability of presenting a Bevy frame inside GPUI on each target. Record the chosen bridge only after actual resize, input, image and timing evidence.

Use an empty project as the first editor template. Opening, previewing and exporting it must work on a machine without Sandbox. Offer Sandbox as an optional package template with explicit dependencies. Keep its tool palette and content outside the editor executable.

## First import

Use one original Blender test scene containing a hinged gate, an independently named frame, a moving panel, a textured mesh, a collider, a sensor marker, a pivot, a light and an animated child. Export both a self-contained GLB and glTF with external buffers and textures. Blender supports exporting custom properties as glTF extras. [Blender glTF exporter](https://docs.blender.org/manual/en/4.4/addons/import_export/scene_gltf2.html)

**Proposed contract.** Use a versioned WRECKSHOP namespace in extras or an adjacent recipe for stable IDs, role, pivot, collision, marker, socket, spawn and other authored metadata. Include an explicit mapping for externally authored assets. Keep sources intact. A display name, absolute path, array index or transient Bevy handle cannot provide stable identity. Treat audio as a related asset referenced by ID.

| Input | Reuse | What to add and verify |
| --- | --- | --- |
| glTF and GLB | [Pinned Bevy loader](../../engine/bevy/crates/bevy_gltf/src/loader/mod.rs), scenes, meshes, transforms, lights, skinning and animation support | Verify axes and units once, handedness, winding, tangents, node hierarchy, pivots, bounds, rig, clips, markers, missing buffers and required extensions. Compare geometry and IDs across both exports. |
| Textures | Bevy image and sampler assets | Check sRGB base color and emissive versus linear normal, occlusion and metallic/roughness data. Test UV sets, alpha, mipmaps and memory limits. Begin with PNG. Check HDR and KTX2 on target hardware. Test JPEG in GLB and external references, with explicit conversion or a clear rejection until supported. |
| Materials | Bevy PBR and typed material handles | Map each supported channel, scale, double-sided and alpha setting. Report unsupported material nodes and extensions. Keep an override on reimport. Compare a reference scene in editor and packaged client. |
| Audio | Bevy audio and spatial emitters | Start with verified Vorbis playback. Associate cues by asset ID. Test playback, loops, volume groups, cancellation, distance and one-shot deduplication. Evaluate creator WAV conversion separately. |
| Colliders and joints | Rapier shapes, sensors, bodies and constraints | Validate primitives and convex shapes first. Reserve triangle meshes for appropriate static geometry. Define explicit scale, offsets, mass, friction, collision groups, anchors and limits. Draw collision overlays and test contact in simulation. A rendered mesh proves only the visual import. |
| Scene metadata | Loaded node, scene, mesh and material extras and shared schemas | Resolve stable references, validate required types, report unknown optional data and reject duplicate IDs or missing targets. Check editor-only markers, spawn points, provider links, namespaces and realm-specific output. |

Use an explicit source → normalized asset → platform cook → package pipeline shared with the CLI. Record importer version, source digest, dependency closure, conversion settings, bounds, origin and notices. Separate gameplay identity from platform-specific presentation bytes. Stage changes and revalidate references before replacing an eligible result. Preserve the prior working asset on a failed import. Preview and export from clean inputs with no project plugin installed.

**Pass condition.** Move and rename the mesh in Blender, export again, change one texture and remove a referenced marker. Show the minimal changed set and the broken reference. Fix the marker, keep local overrides, reopen, undo, build twice and compare manifests. Load the cooked gate graphically on Windows hardware. Follow with Linux CPU import, cook and headless simulation without a renderer. Keep Linux viewport checks pending until real hardware qualification before launch. Repeat on Apple silicon for its follow-up. Native `.blend`, direct FBX and arbitrary Blender node graph conversion require separate evidence and follow the first pipeline.

**Independent asset releases.** Install a map that refers to a separately
versioned prefab, material and Wasm gameplay provider on a clean machine.
Record each exact dependency and cook variant. Remove a required release,
then break a stable reference and attempt an incompatible update. Identify
the missing owner and field in each case. Keep the last playable composition
intact. Restore it and compare the map, overrides and gameplay with a clean
installation using the same versions.

## Authoring and tools

- **Editing workflows.** Build typed connections between events and actions without requiring code. Validate payloads and show the receiving package, scope and failure reason. Edit animation clips, transitions, markers, materials and shader parameters with a live preview and an undoable change. Test text composition, keyboard navigation, localization and display scaling in the editor as well as the game.
- **Play and recovery.** Keep edit undo, saved project revisions, package profiles and in-game undo independent. Start the standard loader with the disposable snapshot and the resolved project. For qualification launch a fresh, unmodified game build with that same project. Compare the guest artifacts and ABI, loader path and observable results across preview, client and server. A stopped or failed session cannot silently rewrite the authored scene.
- **Scenes and prefabs.** Use Bevy composition and test [world serialization](../../engine/bevy/crates/bevy_world_serialization) against a bounded set of editable components. Keep an explicit versioned authored model with stable IDs. Support nested prefabs, variants, local and world gizmos, multi-edit, snapping, bookmarks, reparenting, contextual editing, selective apply and revert. Preserve intentional overrides. Show effects on closed scenes, orphaned values and inbound references before a multi-file operation. Recover interrupted writes and detect concurrent disk edits.
- **World scale.** Group persistent state by world and cell. Plan streaming by simulation readiness, dependencies and interest. Preserve cross-cell references, joints, dormant state and stable IDs. Test leave, return, late join, cell handoff and missing content. Never load a save as a raw dump of editor or Bevy process state.
- **Shared CLI.** Provide templates for blank games, Sandbox modes, tools, libraries, services, maps and content packs. Plan create, check, cook, test, run, pack, profile, migrate, diagnose, restore and publish preview through one project model. These are planned operations. Only the [documented launcher commands](../../README.md#windows-x64) exist today. Produce matching manifests, diagnostics and noninteractive outcomes. Support external editing, completion, source mapping and breakpoints when symbols permit.
- **Testing and inspection.** Show selected entity, origin of each value, owning package, provider, audience, cost, pending commands and last refusal. Mark missing trace information explicitly. Correlate server, worker and each client by session and tick. Include a correction trace, a busy frame and a source-linked import error. Keep private symbols out of normal exports.
- **Integrated Git.** Support local creation and clone, status, stage and unstage, commit, branches, diff, history, stash and restore, remote management, fetch, pull, push, merge, revert and recovery. Use a three-way merge by stable ID that preserves ordering and independent field edits. Require explicit choices for conflicting values, delete-versus-edit, ambiguous moves and binary mismatches. Revalidate before writing. Detect LFS and locking availability. Protect unsaved changes. Exercise Windows/Linux edits, offline work and a lost remote. An untrusted project opens without repository commands, hooks, builds or native tool activation.
- **Editor extensions.** Retain EGP's creator-built command, panel, inspector, gizmo and import workflows. Evaluate a versioned editor-only C interface with a C++ wrapper to preserve the original extension exercise in the Rust editor. Native code has editor privileges. Require explicit local approval of the exact project and build, renewed on change. Allow direct sharing, manual install, disable, safe startup and recovery. Keep tools outside gameplay addon discovery, network joins and runtime exports. Prove a stock installation can build and play the authored result with unchanged public runtime contracts.
- **Publishing.** Preview exact contents, version, dependencies, permissions, target listing and changes. Share build and validation logic with local export and the [Workshop flow](packages.md#distribution). Keep a dry run separate from an explicit publish action.

## Game UI and shader assets

Game menus, HUDs, tools and interactive 3D panels use Bevy UI. Support code-driven construction and optional data-only layouts against the same checked widgets. Test localized text, font fallback, scaling, clipping, accessible labels, keyboard and controller navigation, pointer capture and world hit coordinates on moving surfaces. Allow authorized replacement of a full game HUD or menu. Keep platform consent, recovery, microphone and moderation controls visible and independently operable. A visual effect never acquires input authority.

### Shader assets

Use [package-local WESL source](../../sdk/shaders/README.md) and Bevy's existing shader and render paths. Keep Bevy's own shaders intact. A package may supply a shader alone or alongside Wasm. Avoid embedding publisher GPU binaries, introducing a second renderer or requiring a gameplay runtime to preview materials.

Carry the editable WESL source and dependency closure in the pack. Plan an isolated cook and validation step for creator assets. Keep pipeline creation and GPU work in the trusted Bevy renderer. Require native main-scene resolution in gameplay and editor previews. Exclude upscaling, reconstructed lower-resolution scenes and generated frames. Compare the actual scene and output extent again after resizing. Smaller auxiliary shadow or bloom buffers are allowed.

1. Declare stable asset IDs, source dependencies, stages, entry points, variants, typed parameters, device features, resources, read/write sets and budgets. Resolve imports from the pinned dependency closure. Preview, cook and load through the same policy.
2. Validate normalized sources, layouts, allowed access, bounded work and the pass graph before admitting a pipeline. Check device support, overlapping writes, history dependencies and combined allocations. The host controls resource creation, device generations and submission. A headless server can check package requirements independently of a graphical client's pipeline result.
3. Provide typed material updates, effect selection, bounded compute requests, cancellation and small asynchronous results where permitted. Keep other packages' private data, hidden state and platform overlays outside accessible resources. No client GPU result can decide authoritative hits, ownership or rewards.
4. Cover spatial materials and shadows, UI and world panels, sky and fog, particles, post-processing and compute. Measure per-variant compilation, memory, dispatch and frame cost. Compare native-resolution reference scenes on Vulkan and Metal with declared tolerances, including motion, resize and device loss. Distinguish baseline lighting from optional Solari trials.
5. Scope generated caches by package, exact source closure, engine, compiler, policy, layout, device and driver. Compare cold, warm and process-restart paths. Test stale variants, a cache clear during compilation, changed grants and device recreation. Reject a failed required effect with an actionable reason. Offer an explicit stock option only where the effect is optional. Preserve platform recovery controls.

See [S0–S6](acceptance.md#graphics) for release evidence. The movement ABI has no shader operations. New calls require their own contract and tests.

## Creator workflows

The first viewport proves the window and simulation boundary. The release editor must also complete these workflows from a clean installation. Use the [SDK exercises](acceptance.md#creator-exercises) as small, independent projects. Exercise every language through the real guest path.

| Creator action | Result to verify |
| --- | --- |
| Start a project | Pin editor, SDK, document formats and target templates. Support side-by-side installs, offline repair, explicit project upgrade and an affected-project preview before removing a version. Removing a recent-project shortcut leaves the project intact. |
| Assemble an interaction | Wire a trigger to a door, pickup, sound or conditional spawn using typed data. Show payload, receiver, side, order, delay, repetition and cancellation. Validate at cook and again at use. Report cycles and broken links at the responsible field. |
| Change a prefab | Edit in context, selectively apply, revert or unpack an instance. Preserve world placement and stable IDs. Compare closed scenes, external references and ordered children. Recover from interrupted writes without losing unrelated edits. |
| Test locally | Start one isolated server and two fresh clients through the standard loader from one profile. Reproduce through the CLI. Show process, player, package, tick, order of modifiers and the actual correction. Follow a failed request back to its source when symbols are available. Report an unknown cause when the trace is incomplete. |
| Iterate | Reload the whole multiplayer preview group at one tick. Introduce a failure with an operation in flight. Retain the last coherent preview marked stale, discard candidate callbacks and preserve unsaved edits. On successful replacement, invalidate old handles and verify exactly one handler and subscription per active instance. Restart the cohort for incompatible state. Installed play always restarts. |
| Share the result | For each language use a clean installed SDK to create a blank mode and tool. Inspect a refusal, run two clients, diagnose a correction, profile a busy frame, pack a map and service and install in a second profile. Compare editor and CLI manifests, dependencies, errors and tool-free gameplay. |

**Native editor tool exercise.** The standalone application stays in Rust. Trial a versioned authoring-only interface with explicit memory ownership, values, threading, lifetimes, document revisions, cancellation and errors. Use a small C++ consumer to prove interoperability. Treat approved in-process tools as having the user's editor privileges. The interface exposes commands, panels, inspectors and document operations. Tools can produce ordinary data and request document edits. Direct Bevy access, play-world handles, native runtime entry, new guest imports and custom project loaders are outside the tool contract. The standard loader runs the authored result through the public gameplay ABI.

1. **Create** a command, dockable panel and inspector in an external project using the packaged editor SDK. Build only on the author's explicit action. Keep the manifest inert.
2. **Install** a folder and then an archive on a second workstation. Show the publisher, target, editor ABI, license, dependencies, exact contents and privilege. Distinguish missing, disabled, incompatible, changed and blocked. Reject ambiguous paths, conflicting names and install hooks. A copied setting, signature, repository clone or collection subscription never grants permission.
3. **Enable** after local approval of the exact project, tool and dependency set. Change a nested instance, undo, make a different edit and save. Require fresh approval for altered dependencies. Verify unchanged stock SDK operations, imports, descriptors and gameplay capability ceilings.
4. **Disable** while a task is pending. Stop further callbacks, preserve unsaved work and defer unsafe unloading to a clean editor start. Reopen in safe mode with tools off. Test revoked approval, a missing dependency and a changed ABI. Build from a fresh checkout with no tool present. Exercise preview, client, standalone, listen and dedicated play through the standard loader. Compare guest artifacts, imports and gameplay outcomes with the tool-enabled authoring case. Inspect installed files and modules after a clean export, incremental export, upgrade and join.

**Git exercise.** Use two workstations and verify local edits while offline. Open an untrusted clone without even an automatic status command. Use the approved Git integration and ordinary OS credential storage. Show changed IDs and fields, excluded caches, personal settings, staged state, divergence and unavailable Git, LFS or locking support. Review the effect of branch, discard, merge and restore operations on unsaved files. Preserve a recovery point. Merge different fields, resolve an ambiguous move, recover a discarded binary, cancel a dirty switch and interrupt a remote operation. No automatic force push, destructive rewrite or silent data conversion. External actions have their own confirmation and recovery outside document undo.

**Whole editor check.** Inventory every view, including paths created only on demand. Cover new and existing projects, windows, menus, popups, themes, hierarchy, Inspector, docks, importer options, viewport, animation, shader text, debugging, settings, accessibility, preview, save, export, Workshop, Git, tool approval, contributed panels, recovery, safe mode and errors. Name each owner and test. Record a separate result on every OS due for release. Keep the three [UI workloads](acceptance.md#gameplay-editor-and-services) independent.

- Update, filter and drag inside a scrolling inventory. Preserve selection, tooltip, keyboard and controller behavior across a modal. Prevent click-through.
- Interact with a moving world panel using the displayed frame. Use [Bevy's ray-to-UV example](../../engine/bevy/examples/ui/render_ui_to_texture.rs#L155) for texture-backed pointer input. Cut the camera and reverse a cell crossing during a drag. Preserve the correct target and focus or cancel capture on occlusion, removal or focus loss. Visible geometry cannot make a cell simulation-ready.
- Trigger the same action from a nearby prompt, the moving panel and a menu. Compare the confirmed result and count one dispatch per invocation. Dismiss a modal or remove the target and verify one remaining input context.
- Multi-edit in the Inspector, compose localized text, move between displays, dock, undock, undo and redo. Preserve pending edits, selection, scale, shortcuts and layout. Provide dock and move commands where dragging is unavailable.

For both UI systems inspect the live accessibility tree with narration enabled. Compare labels, values, focus and state changes with the visible view. Test missing or failed accessibility support, predictable keyboard and controller order, nested modal return, contrast, cues independent of color, reduced motion, RTL, mixed scripts, plurals, IME, grapheme selection, justified text, soft hyphens, clipboard restrictions and missing glyphs. Confirm protected prompts stay reachable.

**Iteration trials.** Time clean setup to first movement and warm source save to first observed change. Separate compiler acquisition, build, admission and preview. Compare a handler edit, a schema edit and a failed reload. Try 50 components, a theme switch, 5,000 assets, 10,000 scene objects and reimport during editing. Record first usable frame, stalls, lost focus, unfinished undo and any error without a remedy. These are comparison workloads.

## Visual quality

Use the pinned Bevy renderer and its native backend. Compare original reference scenes for a stylized and a realistic material, the gate, animated drone, changing weather and a moving world panel. Capture a nonempty scene and a moving sequence with world revision, camera, input, transforms, quality settings, program, pipeline, device and driver. Match color, alpha, orientation, depth, motion, lighting, shadows, instance poses and hit positions. Set tolerances before capture. Compare exact integer and layout results exactly. Record first-use stalls separately from warm frames.

Verify mesh bounds, LOD, instance data, sampler limits, color spaces, texture residency and material versions. Distinguish texture mips from world-cell streaming. Evaluate SDR transforms, AgX, HDR display, cached shadows, streamed geometry and optional Solari features independently on qualified hardware. Mark missing effects explicitly. Match native dimensions after minimize, resize, restore and device recreation. Only retire a resource once its readers and previous GPU work have finished or the lost device has been safely torn down.

Try 100,000 virtual rows and 300 moving labels separately from mandatory UI checks. Reorder a focused row, switch languages during composition, resize repeatedly and inspect the first restored frame. Measure shaping, layout, input latency, draw count, retained state and cleanup. Preserve the [performance method](acceptance.md#performance-method) for actual game workloads.

### Accessible first session

Client owns the packaged keyboard and screen-reader journey for UI-01.
From a clean install, open the launcher offline, pick a profile, reach
play, return to the menu, cancel a failed network join and resume the
local game after restart. Check the focus order, names, errors and recovery
actions in the launcher and the standalone menu. Test the same result with
controller focus where supported. Capture actual narration on each target.

On Linux, qualify the [Unix AccessKit backend](../../engine/bevy/crates/bevy_winit/Cargo.toml#L16)
for the game. Inspect the resolved `accesskit_unix` feature and test the
installed accessibility service. Its [workspace feature list](../../Cargo.toml)
does not explicitly request it. Test GPUI's editor tree independently.
A visible label, TTS playback or an accessibility dependency alone cannot
satisfy this check.

## Pipeline checks

Start from [Bevy's WESL source and compilation route](libraries.md#shader-source-and-compilation). The author edits one WESL source. Keep generated WGSL internal. Support highlighting, completion, source diagnostics and material preview. Decline publisher binaries and visual shader graphs or conversion aliases. This leaves non-shader graph and connection tools available.

1. **Resolve.** Identify the immutable package, source index, imports, asset IDs, variants, entry points and device profile. Permit source-only packages and shared public providers. Verify a highlight material without loading any gameplay, including when only the server has private code.
2. **Check the final program.** Bound input, compile work and expansion. Require final stage, layout, operation and resource verification after specialization. Reject any required case that cannot be checked. Host policy sets ceilings independently of compiler success. Require Daybreak review for the untrusted boundary. No creator compiler or worker owns the live device.
3. **Reserve and submit.** Bevy owns the render graph. Verify initialized views, pass order, writes, aliases, per-view histories and aggregate memory, draws, dispatches and results. Check effective grants before submission. Keep protected overlays and their input outside all creator surfaces and history. Return only small authorized typed results asynchronously after checking every contributing input.
4. **Invalidate and recover.** Distinguish package program keys from driver-specific pipelines. Serialize publication by key and generation. Cancel queued work after revocation and discard obsolete results without premature resource reuse. Verify device loss, owner change and cache clear during compilation and submission. Do not wait indefinitely for a lost device. Requalify and issue new handles.
5. **Compare.** Use the same pinned WESL and assets in clean offline and incremental editor and CLI cooks. Change one shared import and compare invalidated entries, manifests and source-linked errors. Give parser tests, CPU cache concurrency, Linux race instrumentation and physical GPU results distinct verdicts. Perform the Linux CPU cases without requiring Vulkan. Retain separate device checks for every graphical target.

**Module identity.** The [pinned Bevy cache](../../engine/bevy/crates/bevy_shader/src/shader_cache.rs#L408)
can replace a registration at the same WESL path. Map local module names
to renderer identities scoped by the resolved package, version and canonical
source path. Preserve the original path in diagnostics. Install two packages
that both import `common.wesl`. Edit one import, rebuild and restart.
Only its dependents may change. Shared public imports must resolve to
their declared release and content identity.

**Baking and compression.** The [Bevy lightmap path](../../engine/bevy/crates/bevy_pbr/src/lightmap/mod.rs)
consumes external bakes. Start with a Blender-baked scene. Verify UV sets,
exposure, seams and matching editor and installed client output. Change a
light, rebake and compare invalidated dependencies in clean and incremental
cooks. For each retained texture format compare decoded color channels,
alpha, normal data, mip levels and HDR range where applicable. Check the
actual fallback on devices without the preferred format.

The [shader review](coverage/shaders.md) specifies each family, invalid input, resource limit, cache case, old producer and retirement reason. Use it with the [embedded pipeline inventory](coverage/embedded.md#e432--9--shader-delivery-audit) for S0–S6. Classify actual Bevy variants from build records and observed requests before claiming parity. No inherited shader file count measures WRECKSHOP runtime coverage.
