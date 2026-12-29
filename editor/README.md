# WRECKSHOP editor

This directory is the home of the planned standalone native Rust editor.
It has no executable or Cargo target yet.

## Design

Build one Bevy application with one event loop and renderer
([D-18](../markdowns/plan/decisions.md)). Use [Bevy UI](../engine/bevy/crates/bevy_ui/)
for layout and [Feathers](../engine/bevy/crates/bevy_feathers/) for dockable
panels, trees and property fields. A Bevy camera draws the scene inside the
active viewport. Picking and camera controls use that viewport's coordinates.
Typing in a field must never move the camera.

Use [Bevy inspection tools](../engine/bevy/crates/bevy_inspector/) to inspect
the selected entity. Store durable edits through project commands so undo,
save and reopen agree. The editor owns selection and panel layout. The game
keeps its own Bevy UI and input state.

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
feature when its implementation lands. The [module table](../markdowns/plan/editor.md#editor-modules)
names each planned module, its first test and its owner. Follow the
[project layout](../markdowns/organization.md) for source names, tooling,
tests and generated files. Enable editor features only in the editor target.
Check client and headless server dependency graphs separately.

Panels and viewport tools submit edits through the same scene commands so one
undo history covers both. The [Wasm editor tool exercise](../markdowns/plan/editor.md#creator-workflows),
[creator API](../markdowns/plan/creator-api.md), [SDK tests](../markdowns/plan/sdk-tests.md)
and [typed diagnostics](../markdowns/plan/diagnostics.md) define the public
route and its evidence.

## Platform boundaries

Keep project commands, panel behavior and the Wasm API portable. Use Bevy's
platform services and confine any native integration to the owning module.
Store project-relative references so moving a project preserves its assets.

Under [D-25](../markdowns/plan/decisions.md), current validation runs on
Windows x64 only, including headless checks. Linux remains a launch target
with separate qualification pending. Apple silicon macOS follows later.

## Proposed first check

Follow the [first viewport steps and EDIT-01](../markdowns/plan/editor.md#first-viewport),
starting on Windows hardware. Compare the docked view to a plain Bevy window
at the same native resolution. Check keyboard navigation, text composition,
screen reader output and picking after resizing the dock.
