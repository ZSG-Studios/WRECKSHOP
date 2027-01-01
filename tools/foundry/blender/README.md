# WRECKSHOP Foundry for Blender 5.3

Foundry exports selected Blender assets to self-contained GLB files using
Blender's bundled glTF 2.0 exporter.

## Install and export

1. From the WRECKSHOP root in PowerShell 7, build the extension ZIP with the command below.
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
$checkout = (Get-Location).ProviderPath
for ($folder = Get-Item -LiteralPath $checkout -ErrorAction Stop; $folder; $folder = $folder.Parent) {
    $ordinary = Get-Item -LiteralPath $folder.FullName -ErrorAction Stop
    if (!$ordinary.PSIsContainer -or ($ordinary.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Not an ordinary checkout ancestor: $($folder.FullName)"
    }
}
$foundryRoot = $checkout
foreach ($segment in '.data','testing','foundry','0') {
    $foundryRoot = Join-Path $foundryRoot $segment
    if (!(Test-Path -LiteralPath $foundryRoot)) {
        New-Item -ItemType Directory -Path $foundryRoot -ErrorAction Stop | Out-Null
    }
    $folder = Get-Item -LiteralPath $foundryRoot -ErrorAction Stop
    if (!$folder.PSIsContainer -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Not an ordinary Foundry output ancestor: $foundryRoot"
    }
}
$foundryOutput = Join-Path $foundryRoot ([guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $foundryOutput -ErrorAction Stop | Out-Null
$foundrySource = Join-Path $foundryOutput 'extension-src'
New-Item -ItemType Directory -Path $foundrySource -ErrorAction Stop | Out-Null
$checkoutSource = Get-Item -LiteralPath (Join-Path $checkout 'tools/foundry/blender') -ErrorAction Stop
if ($checkoutSource.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked Foundry source folder' }
$pending = [System.Collections.Generic.Queue[System.IO.DirectoryInfo]]::new()
$pending.Enqueue($checkoutSource)
while ($pending.Count -gt 0) {
    $folder = $pending.Dequeue()
    foreach ($entry in Get-ChildItem -LiteralPath $folder.FullName -Force -ErrorAction Stop) {
        $relative = [IO.Path]::GetRelativePath($checkoutSource.FullName, $entry.FullName)
        if ($entry.PSIsContainer -and ($relative -ceq 'tests' -or $entry.Name -ceq '__pycache__')) { continue }
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked Foundry source: $relative" }
        if ($entry.PSIsContainer) {
            $pending.Enqueue($entry)
        } elseif ($entry.Extension -ceq '.py' -or $relative -cin 'blender_manifest.toml','README.md') {
            $destination = Join-Path $foundrySource $relative
            [IO.Directory]::CreateDirectory((Split-Path -Parent $destination)) | Out-Null
            Copy-Item -LiteralPath $entry.FullName -Destination $destination -ErrorAction Stop
        }
    }
}
foreach ($name in '__init__.py','blender_manifest.toml','README.md') {
    if (!(Test-Path -LiteralPath (Join-Path $foundrySource $name) -PathType Leaf)) { throw "Missing Foundry package input: $name" }
}
$license = Get-Item -LiteralPath (Join-Path $checkout 'LICENSES/MIT.txt') -ErrorAction Stop
if ($license.PSIsContainer -or !$license.Length -or ($license.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Missing, empty or linked Foundry license source'
}
Copy-Item -LiteralPath $license.FullName -Destination (Join-Path $foundrySource 'LICENSE.txt') -ErrorAction Stop
$blender = (Get-Command blender -CommandType Application -ErrorAction Stop).Source
$foundryZip = Join-Path $foundryOutput 'wreckshop_foundry.zip'
$foundryTemp = Join-Path $foundryOutput 'tmp'
New-Item -ItemType Directory -Path $foundryTemp -ErrorAction Stop | Out-Null

function Invoke-FoundryOffline([string[]]$NativeArguments) {
    $launch = [Diagnostics.ProcessStartInfo]::new($blender)
    $launch.WorkingDirectory = $checkout
    $launch.UseShellExecute = $false
    foreach ($name in @($launch.Environment.Keys)) {
        if ($name -match '^(BLENDER_|PYTHON)' -or $name -ieq 'WRECKSHOP_FOUNDRY_GATE') {
            [void]$launch.Environment.Remove($name)
        }
    }
    $launch.Environment['BLENDER_USER_RESOURCES'] = $foundryOutput
    foreach ($key in 'CONFIG','EXTENSIONS','SCRIPTS','DATAFILES') {
        $launch.Environment["BLENDER_USER_$key"] = Join-Path $foundryOutput $key.ToLowerInvariant()
    }
    foreach ($name in 'TEMP','TMP','TMPDIR') { $launch.Environment[$name] = $foundryTemp }
    $launch.Environment['PYTHONDONTWRITEBYTECODE'] = '1'
    foreach ($arg in (@('--background','--factory-startup','--offline-mode') + $NativeArguments)) {
        $launch.ArgumentList.Add($arg)
    }
    $native = [Diagnostics.Process]::Start($launch)
    try {
        $native.WaitForExit()
        if ($native.ExitCode -ne 0) { throw "Foundry Blender command failed with exit $($native.ExitCode)" }
    } finally { $native.Dispose() }
}

Invoke-FoundryOffline -NativeArguments @('--command','extension','build',
    '--source-dir',$foundrySource,'--output-filepath',$foundryZip)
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
$zip = (Resolve-Path -LiteralPath $foundryZip -ErrorAction Stop).Path
$driver = Join-Path $checkout 'tools/foundry/blender/tests/headless.py'
Invoke-FoundryOffline -NativeArguments @('--command','extension','install-file',
    '--repo','user_default','--no-prefs',$zip)
Invoke-FoundryOffline -NativeArguments @('--python-exit-code','1',
    '--python',$driver,'--',$foundryOutput)
```

To focus on the skeleton, append '--case','installed-rig-skin','--case',
'installed-rig-travel' after $foundryOutput in the final argument array.
The skin case checks attachment and vertex weights. The travel case checks
nine samples at 24 Hz on the deformation joint and continuous forward motion.
The isolated rig selection writes foundry-rig.glb and its digest receipt, with
no prop fixture required. Omit both selectors for all installed cases.
Each run needs a fresh directory. The package excludes tests. The driver
runs from the checkout and uses the [shared fixture reader](../validation/foundry_glb.py).
