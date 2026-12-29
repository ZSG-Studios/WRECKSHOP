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
$foundryOutput = Join-Path $PWD ('.data/testing/foundry/0/' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $foundryOutput -ErrorAction Stop | Out-Null
$blender = (Get-Command blender -ErrorAction Stop).Source
$foundryZip = Join-Path $foundryOutput 'wreckshop_foundry.zip'
& $blender --background --factory-startup --offline-mode --command extension build --source-dir tools/foundry/blender --output-filepath $foundryZip
if ($LASTEXITCODE -ne 0) { throw 'Foundry extension build failed' }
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

After [batch release](../../../markdowns/team.md#repair-batch-rule), use the
[registered Foundry suite](../validation/README.md#registered-suite).
The Windows shell example below documents the original manual procedure.
Keep installed extension and checkout operator results separate.

The [rendering-foundry suite](../validation/README.md#registered-suite) builds
and installs once for all nine installed-extension cases. For the native
entry point, continue in the same PowerShell session after building the ZIP. Use the fresh
output directory once. The offline check installs the extension in an isolated
profile. It checks per-vertex UV and morph assignments, clips, and the exported
mesh's attachment and weights on its deformation joint. The separate
[source operator checks](../validation/README.md) exercise different fixtures.

```powershell
$previous = @{}
try {
    foreach ($key in 'RESOURCES','CONFIG','EXTENSIONS','SCRIPTS','DATAFILES') {
        $name = "BLENDER_USER_$key"
        $previous[$name] = [Environment]::GetEnvironmentVariable($name)
        $path = if ($key -eq 'RESOURCES') { $foundryOutput } else { Join-Path $foundryOutput $key.ToLowerInvariant() }
        [Environment]::SetEnvironmentVariable($name, $path)
    }
    $zip = (Resolve-Path $foundryZip -ErrorAction Stop).Path
    & $blender --background --factory-startup --offline-mode --command extension install-file --repo user_default --no-prefs $zip
    if ($LASTEXITCODE -ne 0) { throw 'Foundry extension installation failed' }
    & $blender --background --factory-startup --offline-mode --python-exit-code 1 --python tools/foundry/blender/tests/headless.py -- $foundryOutput
    if ($LASTEXITCODE -ne 0) { throw 'Foundry installed extension check failed' }
} finally {
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
}
```

Append `--case installed-rig-skin` after `$foundryOutput` on the
`headless.py` line to select only rig attachment and weights. Omit the
selector for all installed cases. Each run needs a fresh directory.
The package excludes tests. Run the script from the checkout so it can use
the [shared fixture reader](../validation/foundry_glb.py).
