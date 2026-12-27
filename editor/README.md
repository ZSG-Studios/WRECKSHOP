# WRECKSHOP editor

This directory is the home of the planned standalone native Rust editor.
It has no executable or Cargo target yet.

## Design

GPUI Community Edition owns the desktop window, panels, text editing and focus.
Bevy crates handle the 3D viewport and gameplay input. Route input to the active
view so typing in a property field cannot also move the camera. The game keeps
its Bevy UI. The editor does not use SDL3.

The native editor uses Bevy for authoring previews, navigation, picking and
gizmos. It edits documents through the [game's shared contracts](../game/shared/).
Play mode launches the standard Rust platform loader from a disposable project
snapshot. The loader is the sole gameplay integration with Bevy and its
libraries. Editor play, clients and servers execute experience, mode and addon
logic as Wasm guests through the same versioned public C ABI, including Sandbox
and all first-party projects. Data, assets and WESL remain separate from gameplay
execution. See the [Wasm gameplay boundary](../markdowns/plan/core.md#wasm-gameplay-boundary).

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
| `play` | Start and stop the standard platform session from an authored snapshot |

Panels and viewport tools submit edits through the same scene commands so
one undo history covers both. The [native editor tool exercise](../markdowns/plan/editor.md#creator-workflows)
uses a separate authoring interface for commands, panels, inspectors and
document edits. That interface exposes only authoring operations and data.
Direct Bevy access and gameplay runtime entry are outside its contract.
Game and server builds must remain independent of GPUI.

## Proposed first check

Start on Windows hardware. Open a scene, resize the viewport and navigate with
the mouse. Release capture on Escape or loss of focus. Edit a property, save,
enter play through the standard loader and move an object through the Wasm
guest path. After stopping, verify that the saved edit remains and the play-mode
movement is gone. Follow with Linux CPU-side document, import and input-routing
checks and headless play through the same loader. Defer graphics testing outside
Windows for this phase. Qualify the Linux viewport on hardware before launch
and the Apple silicon viewport for its follow-up release.
