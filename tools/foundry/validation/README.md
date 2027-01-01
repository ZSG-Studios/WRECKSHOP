# Foundry GLB conformance fixtures

Use the registered Xmake suite from the WRECKSHOP root with local Blender
5.3. PowerShell is optional for the legacy Windows examples below. The
fixture generator registers the Foundry export operator from the checkout in
a background process. The checker reads each GLB with Python's standard
library. A full source run writes two editable `.blend` files and two `.glb` files.
This and the [installed extension check](../blender/README.md) are opt-in.
The Windows multiplayer tests do not run them. Their results cover generated
fixtures only. Inspect the stock drum, material swatches and mechanic separately.
The [Bevy inventory prototype](../bevy/README.md) does not verify playback.

## Registered suite

After [batch release](../../../markdowns/team.md#repair-batch-rule), use the
[Xmake suite runner](../../tests/suites/README.md). Supply the local Blender
5.3 executable path in a JSON file such as `.data/foundry.json`. For source
GLB checks, keep the bundled Python in the original Blender installation.
The host backend resolves its path. Windows x64 is the first qualification
target. Linux x64 and Apple silicon macOS still need independent verification.

The [Foundry runner](../../pipeline/domains/rendering/foundry.lua) holds the
reviewed SHA-256 of Blender and its bundled Python. It refuses any other
executable before starting it, so a Blender update needs a reviewed pin
change. It also blanks inherited `BLENDER_*` and `PYTHON*` variables. Only
those two executables are pinned. Their DLLs, including `python313.dll` behind
the `python.exe` stub, and Blender's startup scripts are not, so the supplied
Blender folder itself is trusted. Supply a reviewed install.

```json
{"rendering-foundry":{"Blender":"path/to/blender.exe"}}
```

```sh
xmake ws --offline --test-inputs=.data/foundry.json test-suite rendering-foundry
xmake ws --offline --test-inputs=.data/foundry.json test-case rendering-foundry/source-wheel-chock
```

Choose either the full suite or an affected case. The
[manifest](../../tests/suites/rendering-foundry/suite.json) lists all 13 IDs.
Nine cases use one installed ZIP and share each generated export.
Three use the checkout's operator. One refuses an unreviewed executable. Invalid scale uses the same chock as
the geometry check. Selecting it alone generates the chock and checks
rejection without claiming a geometry pass. The selection's fresh work
directory contains `foundry/installed` and `foundry/source` when those groups
run. Each has a separate Blender profile. Keep the stage logs and
`foundry/result.json` with the generated files. The runner checks cancellation
between native operations. The generator records completed chock exports
before starting the invalid-scale check. A generation receipt confirms the
files were written and records their SHA-256 digests in a `.sha256.json`
file beside each pair. The checker requires the matching `.blend` and GLB
bytes and emits a separate conformance receipt.
Failed native operations emit a failure marker and leave their logs and any
files already written available for diagnosis.
The [suite coordinator](../../tests/suites/rendering-foundry/run.lua)
routes the selected case to its registered implementation.

## Native source commands

The original commands run all source cases. For one asset append
`--case source-wheel-chock` or `--case source-lever-rig` after `$run` on both
Python invocations. The `source-invalid-unit-scale` case belongs to
`make_fixtures.py` alone. The checker reads the generated fixture files and
digest records without Blender.

```powershell
$run = Join-Path $PWD ('.data/testing/foundry/2/' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run -ErrorAction Stop | Out-Null
$blender = (Get-Command blender -ErrorAction Stop).Source
$python = Join-Path (Split-Path $blender) '5.3/python/bin/python.exe'
$previous = @{}
try {
    $root = Join-Path $run 'blender-user'
    foreach ($key in 'RESOURCES','CONFIG','EXTENSIONS','SCRIPTS','DATAFILES') {
        $name = "BLENDER_USER_$key"
        $previous[$name] = [Environment]::GetEnvironmentVariable($name)
        $path = if ($key -eq 'RESOURCES') { $root } else { Join-Path $root $key.ToLowerInvariant() }
        [Environment]::SetEnvironmentVariable($name, $path)
    }
    & $blender --background --factory-startup --offline-mode --python-exit-code 1 `
        --python tools/foundry/validation/make_fixtures.py -- $run
    if ($LASTEXITCODE -ne 0) { throw 'Foundry fixture export failed' }
    & $python tools/foundry/validation/check_glb.py $run
    if ($LASTEXITCODE -ne 0) { throw 'Foundry GLB conformance failed' }
} finally {
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
}
```

| Case | Expected result |
| --- | --- |
| Wheel chock | Named mount and mesh retain their hierarchy, metre translations, rotation and nonuniform scale after Z-up to Y-up conversion. The five faces form eight indexed triangles with outward winding and matching normals. The mesh uses the yellow enamel material with the authored glTF PBR factors. |
| Lever rig | The named clip moves the tip from 0.5 m to 0.9 m and back along Y. The animation contains 25 samples over one second at 24 Hz. Only the two deformation bones appear in the exported hierarchy and skin. The triangle faces positive Z and uses one influence set. Inverse bind matrices, joint weights and three vertex positions agree at rest and peak. |
| Invalid unit scale | Export rejects scale `0.01` with the metre-scale diagnostic and leaves the existing chock GLB byte-for-byte intact. |

The lever uses a generated two-bone skeleton and an animated control to
exercise Foundry's Rigify export option. Full Rigify assets, installed extension
execution and Bevy import and playback require separate checks. The GLB reader
checks the two fixture formats and expected values, including whether position
and animation time bounds agree with the samples stored in the binary chunk.
