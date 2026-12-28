# Foundry GLB conformance fixtures

Run from the WRECKSHOP root using PowerShell and local Blender 5.3. The
fixture generator registers the Foundry export operator from the checkout in
a background process. The checker reads each GLB with Python's standard
library. Each run writes two editable `.blend` files and two `.glb` files.

```powershell
$run = Join-Path $PWD ('.data/testing/foundry/2/' + (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd_HH-mm-ss') + '-operator')
$blender = (Get-Command blender -ErrorAction Stop).Source
$python = Join-Path (Split-Path $blender) '5.3/python/bin/python.exe'
$previousResources = $env:BLENDER_USER_RESOURCES
try {
    $env:BLENDER_USER_RESOURCES = Join-Path $run 'blender-user'
    & $blender --background --factory-startup --offline-mode --python-exit-code 1 `
        --python tools/foundry/validation/make_fixtures.py -- $run
    if ($LASTEXITCODE -ne 0) { throw 'Foundry fixture export failed' }
    & $python tools/foundry/validation/check_glb.py $run
    if ($LASTEXITCODE -ne 0) { throw 'Foundry GLB conformance failed' }
} finally {
    $env:BLENDER_USER_RESOURCES = $previousResources
}
```

| Case | Expected result |
| --- | --- |
| Wheel chock | Named mount and mesh retain their hierarchy, metre translations, rotation and nonuniform scale after Z-up to Y-up conversion. The five faces form eight indexed triangles with outward winding and matching normals. The mesh uses the yellow enamel material with the authored glTF PBR factors. |
| Lever rig | The named clip moves the tip from 0.5 m to 0.9 m and back along Y. The animation contains 25 samples over one second at 24 Hz. Only the two deformation bones appear in the exported hierarchy and skin. Inverse bind matrices, joint weights and three vertex positions agree at rest and peak. |
| Invalid unit scale | Export rejects scale `0.01` with the metre-scale diagnostic and leaves the existing chock GLB byte-for-byte intact. |

The lever uses a generated two-bone skeleton and an animated control to
exercise Foundry's Rigify export option. Full Rigify assets, installed extension
execution and Bevy import and playback require separate checks. The GLB reader
checks the two fixture formats and expected values.
