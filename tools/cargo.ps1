#Requires -Version 7.2
# Pass arguments to Cargo at the repository root and restore the caller's environment.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/workspace.ps1"
$arguments = $args
$TestAssets = $arguments -contains 'test'
$cargo = 'cargo'
if ($IsWindows) {
    $cargo = "$rust/bin/cargo.exe"
    foreach ($exe in $cargo, "$data/tools/bin/zig-cc.exe", "$($paths.zig)/zig.exe") {
        if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Run tools/windows/setup.ps1 first.' }
    }
    # These two only read the crate graph. Everything else may compile.
    if ($arguments[0] -cnotin 'metadata', 'tree') {
        . "$PSScriptRoot/windows/toolchain.ps1"
        Assert-RecordedCompiler
    }
}
Invoke-InWorkspace -TestAssets:$TestAssets { Invoke-Cargo $cargo $arguments }
exit $LASTEXITCODE
