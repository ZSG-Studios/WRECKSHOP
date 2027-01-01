# Foundry stock GLB inventory

This client-only prototype uses the existing Bevy 0.20.1+wreckshop 3D
features. It assumes trusted stock GLBs in metres, Y up, with glTF
metallic-roughness materials. It applies no custom transforms or renaming.

## Integration

1. Include this directory's [compatibility entry](mod.rs) in a trusted stock
   authoring tool with Bevy's default plugins. It re-exports the
   [shared source](../../../game/client/foundry_import/mod.rs).
   The game crate includes that source in its standard client test target.
2. Clear the prior report and drop any superseded request before starting.
   Call `let mut pending = request(&server, "stock/export-42/part.glb")?;`
   with a fresh immutable asset-relative path reserved for this export.
   Use forward slashes and a lowercase `.glb` extension for the pinned loader.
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
enumerate imported targets only. Bevy can expand an indexed mesh to
generate missing normals while leaving the morph samples in the original
vertex layout. The probe rejects changed vertex counts or indexing on
morph-bearing meshes, including when the vertex count is unchanged. Author normals on
morph-bearing meshes. Skin joint counts beyond the loader's limit produce
a warning.
Sparse animation timestamps are unsupported by this loader. Extension
warnings flag data beyond the core stock profile even when Bevy supports
it. Count differences warrant inspection. This probe cannot detect every
discarded attribute or prove animation fidelity.

## Verification still needed

Five unit cases exercise the morph sample layout and two loader-backed
cases cover named morphs and reordering. Each has a separate
[test body](../../../game/client/foundry_import/cases/) and maps to
`client::foundry_import::tests::<function>`. The `native-rust-client-inline`
suite registers all seven. The existing
[`rendering-foundry` suite](../validation/README.md#registered-suite)
covers Blender and GLB conformance. Bevy build, load and playback evidence
are pending.

Source metadata inspected at `6cef49121fcd8ecf90af07955b5f891440577411` gives
these starting expectations. The counts describe the GLB JSON.

| Stock GLB | Scenes | Nodes | Meshes | Materials | Skins | Clips | Morph primitives |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Utility drum | 1 | 6 | 5 | 4 | 0 | 0 | 0 |
| Material swatches | 1 | 3 | 3 | 3 | 0 | 0 | 0 |
| Garage mechanic | 1 | 188 | 6 | 6 | 1 | 1 | 0 |

At integration, compare an independently recorded Blender inventory with
the report, including duplicate names, skin joints and named morphs. Check
rejection of an already tracked path and a second
terminal poll. Check that a missing GLB returns an error and a sparse
timestamp channel raises a warning. Verify scale, orientation, PBR appearance,
bind pose, joint motion and morph deformation separately in the client.

## Generated fixture and result contract

The [Bevy import fixture](../../../game/client/foundry_import/imported_morphs.rs)
generates two GLB 2.0
inputs in a fresh in-memory asset source for each case. Both use three
vertices, cyclic indices `[1, 2, 0]` and two named morph targets. The
negative control omits only the primitive's NORMAL binding, which makes
Bevy remove the indices while retaining the original morph sample order.

- `stock/export 42/two-targets.glb` must produce a single report under that path with
  both morph names in order, `morphs=2/2` and no warnings. The case
  fixes the full expected row list independently of the probe.
- `reordered.glb` must reach the importer and produce the exact
  indexing error asserted by the case. Reject a timeout, missing asset
  or loader error as an invalid negative control.

Each case checks that the request refuses an uppercase extension and a
duplicate pending load, and that its terminal outcome consumes the request.

When registering these cases, retain the exact generated GLB bytes or
bind their independently computed digest, case identity, pinned revision
and actual terminal outcome in the run receipt. Preserve failures and
require the expected path on success. The cases use Bevy's real loader
without a renderer. Scene spawn and playback require separate evidence.
