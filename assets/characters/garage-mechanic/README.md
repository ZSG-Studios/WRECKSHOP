# Garage mechanic

An adult Sandbox mechanic in faded denim overalls, a grey work shirt and black
leather work shoes. The fitted workwear has an original stitched Bay 3 patch.
The resting character stands 1.703 m tall with the soles at ground level.

- [Editable Blender source](garage-mechanic.blend) (5.08 MB) includes the fitted
  meshes, packed textures, hidden metarig, generated Rigify armature and editable
  control animation. The skin mesh contains the exposed surfaces of the clothed
  character. The fitted body shape is baked.
- [glTF 2.0 preview](garage-mechanic.glb) (1.99 MB) uses metres, Y up, negative Z
  forward, six named meshes, embedded PBR textures, 181 deform joints, and 31,924
  triangles. The one-second `Mechanic_Check` motion exercises the head, chest
  and right arm.

Open the source in Blender 5.3. Frame 1 is the neutral pose and frame 16 shows
the peak of the check motion. Select `Mechanic_Rig` and enter Pose Mode to edit
the animation. The generated Rigify sidebar uses the embedded
`Mechanic_Rig_ui.py` script. Use Run Script in Blender's Text Editor if you want
to load that panel for this file.

To reproduce the original export settings, select `Mechanic_Rig` and the six
character meshes in Object Mode. Use Blender's glTF 2.0 exporter with **GLB**,
**Selected Objects** and **+Y Up**. Enable **Apply Modifiers**, disable shape
key export and choose **JPEG** at quality 90 for opaque textures. In Animation,
choose **Active actions merged**, name the merged animation `Mechanic_Check`,
and enable **Always Sample Animations** and **Export Deformation Bones Only**.

## Verification

The tracked GLB matches the export used in the original Blender 5.3.1
round-trip. That export contained 31 clip samples, all six mesh names, only
deformation joints, and seven embedded images. At the beginning, peak and end
of the motion, the largest difference from the earlier authoring file was under
0.001 mm at three sampled joints and under 2.8 mm across the sampled mesh
surfaces. The earlier source was visually checked at rest and in motion. A renamed-clip
negative control failed at the expected assertion on an earlier export.

The tracked Blender file has a different byte identity from the authoring file
used for that comparison. Reopen the tracked source and repeat the bind pose
and motion comparison before relying on the measurements for this pair.
Sandbox acceptance also requires Bevy import, playback and inspection of the
alpha-blended hair and brows. `Mechanic_Check` is a rig check.

## Licensing

The local MakeHuman/MPFB 2.0.18 installation supplied the CC0 1.0 human
basemesh and system assets. The installed [MakeHuman Community](https://www.makehumancommunity.org/)
pack identifies `male_worksuit01`, `shoes03`, `short01`, `eyebrow001`, the
`low-poly` eyes with the `brown` material, and `middleage_asian_male` skin
as CC0. The basemesh header identifies the same dedication and credits Data
Collection AB, Joel Palmius and Jonas Hauquier. The WRECKSHOP-authored
customizations follow the [repository asset terms](../../../LICENSE.md).

The embedded generated Rigify control UI uses Blender Foundation Rigify code
under [GPL-2.0-or-later](Rigify-GPL-2.0-or-later.txt). The GLB contains the
exported mesh, materials, deform skeleton and sampled animation data.
