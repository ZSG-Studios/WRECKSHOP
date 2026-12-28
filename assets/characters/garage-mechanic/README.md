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
to load that panel for this file. To export again, select the generated rig and
the six character meshes, use GLB with +Y Up, enable Always Sample Animations
and Export Deformation Bones Only, and name the merged active animation
`Mechanic_Check`.

## Verification

Blender 5.3.1 reopened the packed source and imported the GLB into an empty
scene. At the beginning, peak and end of the motion, the largest difference
was under 0.001 mm at the three sampled joints and 2.8 mm across the sampled
mesh surfaces. The GLB contains 31 samples for the clip, the expected mesh and
joint names, and seven embedded images. A copy with a changed clip name failed
verification at the expected assertion.

The source was visually checked at rest and in motion. The asset still needs
Bevy verification before Sandbox acceptance, including import, playback and
the appearance of the alpha-blended hair and brows. The sample clip is a rig
check.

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
