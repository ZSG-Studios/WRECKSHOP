# WRECKSHOP editor

This directory is the home of the planned standalone native Rust editor.
It has no executable or Cargo target yet.

## Design

GPUI Community Edition owns the desktop window, panels, text editing and focus.
Bevy crates handle the 2D and 3D viewport and gameplay input. Route input to the active
view so typing in a property field cannot also move the camera. The game keeps
its Bevy UI. The editor does not use SDL3.

Creators target WRECKSHOP. Native Rust owns the Bevy integrations and diagnostic
collection. Creator-written development tools and editor extensions compile to
Wasm, including tools written in C++.
They use an editor-only operation set on the common public versioned Wasm C ABI.
The interface exposes typed project, document and diagnostic operations. Bevy
links and creator DLLs stay outside the SDK.

Play starts the standard native Rust loader with a disposable snapshot of the
chosen project, its resolved experience, mode and addon graph, effective
settings and realm profiles. That loader is the sole gameplay integration with
Bevy and its libraries. Editor Play, clients and servers use the same gameplay
Wasm path and public ABI. The editor-only operation set is unavailable in player
and server contexts. See the [Wasm gameplay boundary](../markdowns/plan/core.md#wasm-gameplay-boundary).

## Stock editor and optional tools

The core owns the window and focus, project loading, documents, undo and save,
a basic viewport, extension discovery and recovery, standard Play handoff and
essential import, cook and export services. It remains usable with every
extension disabled. From a blank 2D or 3D project, use basic scene and property
editing to place content, import assets, run Play or local multiplayer and
prepare a publishable export through the shared services.

Most advanced first-party tools ship as individual, optional Wasm extensions
on the same public authoring surface as external tools. Bundling a tool leaves
projects and game packages independent of it. Each tool has its own settings,
declared authoring dependencies and enable state. Disabled tools stay off at
startup, and safe mode opens with all extensions off. Disable retires pending
work and callbacks while preserving document edits and undo. Reenable restores
tool settings with fresh handles. Open, edit, recook and play ordinary output
on a stock installation. See the [workflow map](../markdowns/plan/editor.md#core-and-optional-tools)
for optional views and links to external art, audio, source editing and Git tools.

## Proposed module boundaries

Keep startup limited to application setup and module registration. Add each
feature when its implementation lands. Follow the [project layout](../markdowns/organization.md)
for source names, tooling, tests and generated files.

| Module | Responsibility |
| --- | --- |
| `interface` | GPUI window, docking, scene tree and property panels |
| `viewport` | Bevy render target, camera, picking and transform handles |
| `input` | Focus, capture and routing to editor tools or play mode |
| `scene` | Authored state, selection, edit commands, undo, redo and save |
| `assets` | Import and reimport through the shared asset pipeline |
| Editor tool host | Discover, activate and retire locally selected Wasm tools |
| `play` | Start and stop the standard platform session from an authored snapshot |

Panels and viewport tools submit edits through the same scene commands so
one undo history covers both. The [Wasm editor tool exercise](../markdowns/plan/editor.md#creator-workflows)
covers discovery, explicit local activation, gizmos, undo, reimport, cleanup,
safe mode and reopening the authored project without the tool. The
[creator API](../markdowns/plan/creator-api.md) and [SDK tests](../markdowns/plan/sdk-tests.md)
define the public route and evidence. Use [typed diagnostics](../markdowns/plan/diagnostics.md)
to inspect the live package graph, active and failed instances, settings and
timings, and follow a slow sample to its addon and matching source when available.
Game and server builds remain independent of GPUI.

## Proposed first check

Start on Windows hardware. Open a scene, resize the viewport and navigate with
the mouse. Release capture on Escape or loss of focus. Edit a property, save,
enter play through the standard loader and move an object through the Wasm
guest path. After stopping, verify that the saved edit remains and the play-mode
movement is gone. Follow with Linux CPU-side document, import and input-routing
checks and headless play through the same loader. Defer graphics testing outside
Windows for this phase. Qualify the Linux viewport on hardware before launch
and the Apple silicon viewport for its follow-up release.
