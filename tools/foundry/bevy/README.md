# Foundry stock GLB inventory

This client-only prototype uses the existing Bevy 0.20.1+wreckshop 3D
features. It assumes trusted stock GLBs in metres, Y up, with glTF
metallic-roughness materials. It applies no custom transforms or renaming.

## Integration

1. Include `mod.rs` in a client tool with Bevy's default plugins. Keep the
   module out of server builds. No workspace registration is included.
2. Clear the prior report and drop any superseded request before starting.
   Call `let mut pending = request(&server, "stock/export-42/part.glb")?;`
   with a fresh immutable asset-relative path reserved for this export.
   The probe refuses already tracked paths. The check cannot prevent a
   concurrent load or detect replacement of the file in place.
3. Call `poll(&server, &mut pending, &models, &meshes, &clips)` in Update.
   Supply the asset collections for `Gltf`, `Mesh` and `AnimationClip`.
   Continue on `Ok(None)`. On `Err`, report the failure and stop.
   On `Ok(Some(report))`, display `path`, `entries` and `warnings` once.
   Both terminal outcomes consume the handle. A path identifies the request
   only. Bind the original export digest independently for acceptance.

Indices are file-local. Follow scene roots and child indices to distinguish
shared and unused nodes. Names use Rust's debug format, with `None` for
missing names. Scene roots and material names come from the source.
Morph counts show imported versus declared targets. Individual rows
enumerate imported targets only.
Sparse animation timestamps are unsupported by this loader. Extension
warnings flag data beyond the core stock profile even when Bevy supports
it. Count differences warrant inspection. This probe cannot detect every
discarded attribute or prove animation fidelity.

## Verification still needed

Source repair baseline was `34768ea1a470af65c7a7c2bae902f393ad341f9e`
with concurrent Stage One edits. The module remains isolated.
No compile, GLB load, scene spawn, rendering or playback check was run.
At integration, compare an independently recorded Blender inventory with
the report, including duplicate names, skin joints and named morphs.
Expect two imported targets for a three-vertex primitive with six morph
samples. Check rejection of an already tracked path and a second terminal
poll. Check that a missing GLB returns an error and a sparse timestamp channel
raises a warning. Verify scale, orientation, PBR appearance, bind pose,
joint motion and morph deformation separately in the client.
