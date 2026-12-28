# Foundry stock GLB inventory

This client-only prototype uses the existing Bevy 0.20.1+wreckshop 3D
features. It assumes trusted stock GLBs in metres, Y up, with glTF
metallic-roughness materials. It applies no custom transforms or renaming.

## Integration

1. Include `mod.rs` in a client tool with Bevy's default plugins. Keep the
   module out of server builds. No workspace registration is included.
2. Call `request(&server, "stock/part.glb")` for an asset-relative path
   before other loads of that path. Bevy caches handles by path. The probe
   needs retained source metadata and CPU mesh data, which cost memory.
3. Keep the strong handle and call
   `poll(&server, &handle, &models, &meshes, &clips)` in Update.
   Supply the asset collections for `Gltf`, `Mesh` and `AnimationClip`.
   Continue on `Ok(None)`. On `Err`, report the failure and stop.
   On `Ok(Some(report))`, display both `entries` and `warnings` once.
   Drop the probe handle when done.

Indices are file-local. Follow scene roots and child indices to distinguish
shared and unused nodes. Names use Rust's debug format, with `None` for
missing names. Morph counts show imported versus declared targets.
Sparse animation timestamps are unsupported by this loader. Extension
warnings flag data beyond the core stock profile even when Bevy supports
it. Count differences warrant inspection. This probe cannot detect every
discarded attribute or prove animation fidelity.

## Verification still needed

Source inspection baseline was `fabf7ab0cefc9aa11fd1a3579b07b689b8696eec`
with concurrent Stage One edits including the workspace and game manifests.
No compile, GLB load, scene spawn, rendering or playback check was run.
At integration, compare an independently recorded Blender inventory with
the report, including duplicate names, skin joints and named morphs.
Check that a missing GLB returns an error and a sparse timestamp channel
raises a warning. Verify scale, orientation, PBR appearance, bind pose,
joint motion and morph deformation separately in the client.
