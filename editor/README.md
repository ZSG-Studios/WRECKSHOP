# WRECKSHOP editor

This directory is the home of the planned standalone native Rust editor.
It has no executable or Cargo target yet.

## Design

GPUI Community Edition owns the desktop window, panels, text editing and focus.
Bevy crates handle the 3D viewport and gameplay input. Route input to the active
view so typing in a property field cannot also move the camera. The game keeps
its Bevy UI. The editor does not use SDL3.

Reuse the [game's shared contracts](../game/shared/) when opening and testing
[experiences](../experiences/). Keep authoring state separate from play mode.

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
| `play` | Start and stop a separate simulation from the authored scene |

Panels and viewport tools submit edits through the same scene commands so
one undo history covers both. Keep reusable formats and gameplay rules in
their existing owners. Game and server builds must remain independent of GPUI.

## Proposed first check

On Windows and Linux, open a scene, resize the viewport and navigate with
the mouse. Release capture on Escape or loss of focus. Edit a property, save,
enter play mode and move an object. After stopping, verify that the saved edit
remains and the play-mode movement is gone.
