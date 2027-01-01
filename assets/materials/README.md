# Foundry material starters

Three original, tileable materials for workshop props. Use the editable
[Blender library](foundry-material-starters.blend) for authoring. The
[sample GLB](foundry-material-swatches.glb) contains three named swatches
and their embedded textures.

| Material | GLB node and X position | Finish |
| --- | --- | --- |
| Foundry Painted Steel | `Painted Steel Swatch`, −0.28 m | Ochre enamel with sparse chips, dark oxide and exposed steel |
| Foundry Worn Rubber | `Worn Rubber Swatch`, 0 m | Charcoal rubber with fine pores and patches of lower roughness |
| Foundry Workwear Canvas | `Workwear Canvas Swatch`, +0.28 m | Faded brick-red plain weave with fine fiber relief |

In Blender, open the library to inspect the swatches in Material Preview. To
reuse a material, choose **File > Append**, open the blend file, open the
**Material** folder and select a Foundry material. Assign it to a UV-unwrapped
mesh. The sample uses one texture repeat per 0.25 m. Adjust UV density to
match the prop, then re-export as glTF Binary with UVs, normals, tangents and
Y Up enabled.

Each Principled material uses three original 512 × 512 PNG maps. Base color
uses sRGB. The linear metallic-roughness map uses green for roughness and blue
for metallic. The tangent-space normal map uses +Y. In the sample GLB, all
three maps use `TEXCOORD_0` and the normal texture scale is 0.65. The images
are named after their material with the suffixes ` - Base Color`,
` - Metallic Roughness` and ` - Normal` for their respective PBR slots.

## Validation

Headless Blender 5.3.1 appended all three assets from the original library
export into an empty file without texture sidecars. A GLB inspection confirmed
the original embedded PNG bytes, PBR slots, mesh normals and tangents, node
names and material assignments.
Each swatch measures 0.24 m × 0.18 m with 0.032 m of Y-up height in the GLB.
Removing a metallic-roughness reference from the test data triggered the
expected failure. The original GLB re-imported into an empty Blender scene
and rendered on the CPU.

The exporter reported a shared-sampler warning for the packed material
channels. Both channels reference the same image and use identical sampling.
The original library retained its asset previews and all nine packed maps
despite an external thumbnail cache error. The checked-in `.blend` differs
from the library that was opened for that check. Its asset previews, packed
textures and append behavior still need verification. The checked-in GLB
matches the original receipt.

| Artifact | SHA-256 | Evidence |
| --- | --- | --- |
| Checked-in Blender library | `c4c463aa0508a827ce5e40d7db49d0bef182d49e63cc68793d22e08c152f9560` | Current file identity |
| Original Blender library | `550468510a457277e70da3159c910bcdcb2aee88cdf2c30cab8e8176fc7fa80b` | Headless append and preview check |
| Sample GLB | `8105d778819dc17b1f8d764b166ee10fb171f47977da467cb5c58c7bbe93c3c3` | GLB inspection and Blender CPU render |

Independent review of the current library and Bevy rendering remain open.
After verification is released, record the current `.blend` digest before the
append check. Check the asset previews, packed texture roles and color spaces,
then compare the packed maps with the corresponding embedded sample images.
Record the consumed GLB digest separately with the Bevy capture. Under
comparable lighting, check the ochre paint and metallic chips, the rubber's
lower-roughness patches and the canvas weave, including normal-map direction.

The installed Foundry gate texture case checks the 2 × 2 embedded albedo and
metallic-roughness images of its generated `Enamel` material. The source
wheel-chock case checks untextured `Yellow Enamel` PBR factors. The swatches
carry their own nine 512 × 512 images, including tangent-space normal maps.

Validated from the WRECKSHOP main checkout at
`fabf7ab0cefc9aa11fd1a3579b07b689b8696eec` with these new assets and concurrent
workspace changes. Asset creation and validation used Blender and the new
files only. The materials and swatches follow the repository's
[asset license terms](../../LICENSE.md).
