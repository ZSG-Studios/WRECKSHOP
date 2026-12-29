#Requires -Version 7.2
# Pass arguments to Cargo at the repository root and restore the caller's environment.
$ErrorActionPreference = 'Stop'
$callerModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    . "$PSScriptRoot/workspace.ps1"
    $arguments = $args
    $TestAssets = $arguments -contains 'test'
    $cargo = 'cargo'
    if ($IsWindows) {
        $cargo = "$rust/bin/cargo.exe"
        foreach ($exe in $cargo, "$data/tools/bin/zig-cc.exe", "$($paths.zig)/zig.exe") {
            if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Run tools/windows/setup.ps1 first.' }
        }
        . "$PSScriptRoot/windows/toolchain.ps1"
    }
    Invoke-InWorkspace -TestAssets:$TestAssets { Invoke-Cargo $cargo $arguments }
    $status = $global:LASTEXITCODE
    if ($status -isnot [int]) { throw 'Cargo returned no native exit code.' }
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($callerModules ?? [NullString]::Value), 'Process')
}
exit $status
