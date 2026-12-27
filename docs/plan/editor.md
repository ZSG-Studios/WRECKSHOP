# Standalone editor and content pipeline

[Plan](README.md) · [Editor root](../../editor/README.md) · [Runtime](runtime.md) · [Delivery](packages.md) · [Acceptance](acceptance.md)

**Confirmed in voice mode.** Ship a standalone native Rust editor. GPUI Community Edition owns the desktop application and its interface. Bevy crates own viewport rendering and gameplay input. Use Bevy UI for the running game. Leave SDL3 out. Target Windows and Linux first, then macOS. There is no editor executable yet.

## Editor modules

Keep startup thin. Implement only the modules needed by a working feature. Keep editor dependencies out of client, server, worker and shipped game packages. Use the same small subject names for source, tooling, tests and validation.

| Planned folder and run subject | Owner | First independent test |
| --- | --- | --- |
| `editor/interface/` | GPUI window, docking, menus, scene tree, inspectors, text fields and accessible navigation | Dock, move and restore a panel. A modal takes priority over the viewport and returns focus to the correct field. |
| `editor/viewport/` | Bevy render target, camera, overlays, picking, gizmos, previews and render timings | Resize at different display scales, pick the same object and check pixel coordinates after docking. |
| `editor/input/` | Focus, pointer capture, shortcuts and translation to Bevy input | Hold movement, click a number field, type, switch windows and return. No stuck movement or double action. |
| `editor/scene/` | Authored scene, selection by stable ID, edit transactions, undo, redo and recovery | Change a transform from both inspector and gizmo. Undo each edit once and reopen the saved result. |
| `editor/assets/` | Source browser, previews, import recipes, dependencies and reimport reports | Reimport a renamed mesh without breaking an overridden material or duplicating its collider. |
| `editor/play/` | Disposable preview world, local server, test clients, diagnostic links and play/stop | Simulate, stop and reopen. Authored state remains unchanged except for edits explicitly applied through a transaction. |

Keep runtime schemas and reusable asset rules in the shared platform or SDK. Editor controls call those same interfaces. Test actual experience compositions under their own subject. Keep `editor/viewport/` validation distinct from `engine/bevy/core/`. A sample editor trace is `.data/logs/editor/viewport/2026-12-27_15-10-00-focus/` with matching testing and validation folders. Follow the [common retention policy](../organization.md#run-history).

## First viewport

1. Pin and review [GPUI Community Edition](https://github.com/gpui-ce/gpui-ce) for the editor target. Check toolchain compatibility, platform dependencies, notices and the locked dependency graph. Keep one desktop event loop. Route only the active viewport's events into Bevy input resources.
2. Prototype an embedded view with a Bevy camera and an off-screen render target, starting from [Bevy's render-to-texture example](../../engine/bevy/examples/3d/render_to_texture.rs). Determine how to present that output in GPUI on each OS. Verify device ownership, formats, color space, synchronization, window scaling, frame pacing and teardown. Do not assume GPUI can import a Bevy texture directly. Record copies and latency. A diagnostic CPU copy is insufficient evidence for production performance.
3. Use Vulkan for the Bevy viewport on Windows and Linux, Metal on macOS. Identify the desktop compositor separately. Test resizing, docking, minimization, high DPI, moving monitors, device recovery and viewport recreation. Avoid a hidden second application window for normal authoring.
4. Give one owner each keyboard, text, pointer or gamepad action. Mouse capture is explicit and confined to the active view. Release on Escape, focus loss, modal open, stop or view removal. Reset held input, restore the cursor and verify text entry never pans the camera.
5. Load a small scene, edit and save a property, play a separate simulation, move a body, stop and reopen. Check the saved edit and compare canonical authored data before and after play. Apply a selected result only as a deliberate undoable command. Then drive a headless server and two preview clients with one reproducible test profile.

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

**Pass condition.** Move and rename the mesh in Blender, export again, change one texture and remove a referenced marker. Show the minimal changed set and the broken reference. Fix the marker, keep local overrides, reopen, undo, build twice and compare manifests. Load the cooked gate in both graphical targets under early test and in a headless simulation without a renderer. Native `.blend`, direct FBX and arbitrary Blender node graph conversion require separate evidence and follow the first pipeline.

## Authoring and tools

- **Editing workflows.** Build typed connections between events and actions without requiring code. Validate payloads and show the receiving package, scope and failure reason. Edit animation clips, transitions, markers, materials and shader parameters with a live preview and an undoable change. Test text composition, keyboard navigation, localization and display scaling in the editor as well as the game.
- **Play and recovery.** Keep edit undo, saved project revisions, package profiles and in-game undo independent. Preview from a disposable snapshot. For qualification launch a fresh, unmodified game build with the same resolved project and compare results with the preview. A stopped or failed session cannot silently rewrite the authored scene.
- **Scenes and prefabs.** Use Bevy composition and test [world serialization](../../engine/bevy/crates/bevy_world_serialization) against a bounded set of editable components. Keep an explicit versioned authored model with stable IDs. Support nested prefabs, variants, local and world gizmos, multi-edit, snapping, bookmarks, reparenting, contextual editing, selective apply and revert. Preserve intentional overrides. Show effects on closed scenes, orphaned values and inbound references before a multi-file operation. Recover interrupted writes and detect concurrent disk edits.
- **World scale.** Group persistent state by world and cell. Plan streaming by simulation readiness, dependencies and interest. Preserve cross-cell references, joints, dormant state and stable IDs. Test leave, return, late join, cell handoff and missing content. Never load a save as a raw dump of editor or Bevy process state.
- **Shared CLI.** Provide templates for blank games, Sandbox modes, tools, libraries, services, maps and content packs. Plan create, check, cook, test, run, pack, profile, migrate, diagnose, restore and publish preview through one project model. These are planned operations. Only the [documented launcher commands](../../README.md#windows-x64) exist today. Produce matching manifests, diagnostics and noninteractive outcomes. Support external editing, completion, source mapping and breakpoints when symbols permit.
- **Testing and inspection.** Show selected entity, origin of each value, owning package, provider, audience, cost, pending commands and last refusal. Mark missing trace information explicitly. Correlate server, worker and each client by session and tick. Include a correction trace, a busy frame and a source-linked import error. Keep private symbols out of normal exports.
- **Integrated Git.** Support local creation and clone, status, staging, commit, branches, diff, history, stash, fetch, pull, push, merge, revert and recovery. Merge independent field edits by stable ID. Surface conflicts, delete-versus-edit and binary choices. Detect LFS and locking availability. Protect unsaved changes. Exercise Windows/Linux edits, offline work and a lost remote. An untrusted project opens without repository commands, hooks, builds or native tool activation.
- **Editor extensions.** Retain EGP's creator-built command, panel, inspector, gizmo and import workflows. Evaluate a versioned editor-only C interface with a C++ wrapper to preserve the original extension exercise in the Rust editor. Native code has editor privileges. Require explicit local approval of the exact project and build, renewed on change. Allow direct sharing, manual install, disable, safe startup and recovery. Keep tools outside gameplay addon discovery, network joins and runtime exports. Prove a stock installation can build and play the authored result with unchanged public runtime contracts.
- **Publishing.** Preview exact contents, version, dependencies, permissions, target listing and changes. Share build and validation logic with local export and the [Workshop flow](packages.md#distribution). Keep a dry run separate from an explicit publish action.

## Game UI and shader assets

Game menus, HUDs, tools and interactive 3D panels use Bevy UI. Support code-driven construction and optional data-only layouts against the same checked widgets. Test localized text, font fallback, scaling, clipping, accessible labels, keyboard and controller navigation, pointer capture and world hit coordinates on moving surfaces. Allow authorized replacement of a full game HUD or menu. Keep platform consent, recovery, microphone and moderation controls visible and independently operable. A visual effect never acquires input authority.

### Shader assets

Use [package-local WESL source](../../sdk/shaders/README.md) and Bevy's existing shader and render paths. Keep Bevy's own shaders intact. A package may supply a shader alone or alongside Wasm. Avoid embedding publisher GPU binaries, introducing a second renderer or requiring a gameplay runtime to preview materials.

Carry the editable WESL source and dependency closure in the pack. Plan an isolated cook and validation step for creator assets. Keep pipeline creation and GPU work in the trusted Bevy renderer. Use native output as the graphical baseline, with no dependency on upscaling or generated frames.

1. Declare stable asset IDs, source dependencies, stages, entry points, variants, typed parameters, device features, resources, read/write sets and budgets. Resolve imports from the pinned dependency closure. Preview, cook and load through the same policy.
2. Validate normalized sources, layouts, allowed access, bounded work and the pass graph before admitting a pipeline. Check device support, overlapping writes, history dependencies and combined allocations. The host controls resource creation, device generations and submission. A headless server can check package requirements independently of a graphical client's pipeline result.
3. Provide typed material updates, effect selection, bounded compute requests, cancellation and small asynchronous results where permitted. Keep other packages' private data, hidden state and platform overlays outside accessible resources. No client GPU result can decide authoritative hits, ownership or rewards.
4. Cover spatial materials and shadows, UI and world panels, sky and fog, particles, post-processing and compute. Measure per-variant compilation, memory, dispatch and frame cost. Compare native-resolution reference scenes on Vulkan and Metal with declared tolerances, including motion, resize and device loss. Distinguish baseline lighting from optional Solari trials.
5. Scope generated caches by package, exact source closure, engine, compiler, policy, layout, device and driver. Compare cold, warm and process-restart paths. Test stale variants, a cache clear during compilation, changed grants and device recreation. Reject a failed required effect with an actionable reason. Offer an explicit stock option only where the effect is optional. Preserve platform recovery controls.

See [S0–S6](acceptance.md#graphics) for release evidence. The movement ABI has no shader operations. New calls require their own contract and tests.
