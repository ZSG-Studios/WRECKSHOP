# Foundry material starters

Three original, tileable materials for workshop props. The editable
[Blender library](foundry-material-starters.blend) includes Asset Browser
previews and all nine packed maps. The [sample GLB](foundry-material-swatches.glb)
contains three named swatches and their embedded textures.

| Material | Finish |
| --- | --- |
| Foundry Painted Steel | Ochre enamel with sparse chips, dark oxide and exposed steel |
| Foundry Worn Rubber | Charcoal rubber with fine pores and patches of lower roughness |
| Foundry Workwear Canvas | Faded brick-red plain weave with fine fiber relief |

In Blender, open the library to inspect the swatches in Material Preview. To
reuse a material, choose **File > Append**, open the blend file, open the
**Material** folder and select a Foundry material. Assign it to a UV-unwrapped
mesh. The sample uses one texture repeat per 0.25 m. Adjust UV density to
match the prop, then re-export as glTF Binary with UVs, normals, tangents and
Y Up enabled.

Each Principled material uses three original 512 × 512 PNG maps. Base color
uses sRGB. The linear metallic-roughness map uses green for roughness and blue
for metallic. The tangent-space normal map uses +Y.

## Validation

Headless Blender 5.3.1 appended all three assets into an empty file without
texture sidecars. A GLB inspection confirmed the original embedded PNG bytes,
PBR slots, mesh normals and tangents, node names and material assignments.
Each swatch measures 0.24 m × 0.18 m with 0.032 m of Y-up height in the GLB.
Removing a metallic-roughness reference from the test data triggered the
expected failure. The original GLB re-imported into an empty Blender scene
and rendered on the CPU.

The exporter reported a shared-sampler warning for the packed material
channels. Both channels reference the same image and use identical sampling.
The asset previews persisted in the library despite Blender reporting that
it could not write an external thumbnail cache entry. Bevy rendering and
independent review remain unverified.

Validated from the WRECKSHOP main checkout at
`fabf7ab0cefc9aa11fd1a3579b07b689b8696eec` with these new assets and concurrent
workspace changes. Asset creation and validation used Blender and the new
files only. The materials and swatches follow the repository's
[asset license terms](../../LICENSE.md).
