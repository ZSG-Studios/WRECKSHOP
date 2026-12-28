# WRECKSHOP Foundry for Blender 5.3

Foundry exports selected Blender assets to self-contained GLB files using
Blender's bundled glTF 2.0 exporter.

## Install and export

1. From the WRECKSHOP root, build the extension ZIP with the command below.
   In Blender, open **Edit → Preferences → Get Extensions**, choose
   **Install from Disk** from the menu, and select the ZIP.
2. Author at one metre per Blender unit and set **Unit Scale** to **1**.
   In Object Mode, select each object you want in the GLB, including any
   parent empties, rig objects, and children you want to include.
3. Choose **File → Export → WRECKSHOP Foundry (.glb)**. For a generated
   Rigify rig, select its skinned meshes and rig, then enable **Rigify
   Deformation Bones**. The exporter samples once per frame and filters bones
   by Blender's Deform flag. Blender retains a control bone if an exported
   object is parented directly to it. Keep the editable rig in the source
   `.blend` and parent exported attachments to deformation bones.
4. Name the GLB and inspect it in your target viewer. Verify the node tree,
   texture appearance, clip list, and motion.

```powershell
$foundryOutput = '.data/testing/foundry/0'
New-Item -ItemType Directory -Path $foundryOutput -Force | Out-Null
blender --background --factory-startup --offline-mode --command extension build --source-dir tools/foundry/blender --output-dir $foundryOutput
```

The GLB uses Y up and carries object names, parent/child relationships, UVs,
embedded textures, shape keys, and custom properties as glTF extras. Assign
named Blender Actions to the intended objects or shape keys, or stash the
Actions on their NLA tracks. Use the same Action with several slots when its
channels belong in the same clip. Standalone Actions need to be assigned or
stashed on a selected asset to export.

Use Principled BSDF materials with UV-mapped images. For a packed glTF
metallic-roughness texture, route green to Roughness and blue to Metallic
through Separate Color, with the image set to Non-Color. Material messages
identify connected nodes and settings that may need baking. Bake procedural
and layered surfaces to UV textures, then inspect the exported result. The
preflight flags common portability problems and Blender performs the actual
material conversion. Foundry leaves **Apply Modifiers** off to preserve shape
keys. Prepare a separate export mesh if the asset depends on baked modifiers.

## Headless check

Run this from the repository root after building the ZIP. The command uses an
isolated Blender profile and installs the extension without saving preferences.
The fixture creates a prop and a constrained deformation rig, then reads the
GLB bytes to check geometry, clips, and skinning.

```powershell
$foundryOutput = (Resolve-Path '.data/testing/foundry/0').Path
$env:BLENDER_USER_RESOURCES = $foundryOutput
$env:BLENDER_USER_CONFIG = Join-Path $foundryOutput 'config'
$env:BLENDER_USER_EXTENSIONS = Join-Path $foundryOutput 'extensions'
$env:BLENDER_USER_SCRIPTS = Join-Path $foundryOutput 'scripts'
$env:BLENDER_USER_DATAFILES = Join-Path $foundryOutput 'datafiles'
blender --background --factory-startup --offline-mode --command extension install-file --repo user_default --no-prefs (Join-Path $foundryOutput 'wreckshop_foundry-0.1.0.zip')
blender --background --factory-startup --offline-mode --python-exit-code 1 --python tools/foundry/blender/tests/headless.py -- $foundryOutput
```
