#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'launcher' {
    param($copy)
    $run = Invoke-Launcher $copy 'workspace/build' @('build', '-Offline')
    if ($run.Exit -or $run.Receipt.result -cne 'pass' -or
        $run.Receipt.build.artifacts.'wreckshop-dotnet-pack' -cne ('AB' * 32)) {
        throw "Missing packer evidence. $(Format-Run $run)"
    }
    Add-Content -LiteralPath "$copy/tools/runs.ps1" -Value @'
function Get-ArtifactHash([string] $Path) {
    if ([IO.Path]::GetFileName($Path) -ceq 'wreckshop-dotnet-pack.exe') { return 'missing: not built' }
    return 'AB' * 32
}
'@
    $run = Invoke-Launcher $copy 'workspace/build' @('build', '-Offline', '-RunLabel', 'missing-packer')
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.exitCode -eq 0 -or
        $run.Receipt.build.artifacts.'wreckshop-dotnet-pack' -cne 'missing: not built' -or
        $run.Receipt.error -cne 'Receipt lacks a required field: build.artifacts') {
        throw "Missing packer did not fail the workspace build. $(Format-Run $run)"
    }
}
