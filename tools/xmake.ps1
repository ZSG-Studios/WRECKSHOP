#Requires -Version 7.2
# Portable Windows entry point. Forward task arguments unchanged to Xmake, for this checkout only.
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'The portable Xmake bootstrap targets Windows x64.'
}
# PowerShell parses unquoted comma-separated values as a nested array.
$taskArgs = @(foreach ($arg in $args) { $arg -join ',' })
# Slot allocation is handled before archive helpers, installed tools or Xmake are touched.
function Get-ValidationAllocationRequest([string[]] $Arguments) {
    $reserved = @($Arguments | Where-Object { $_ -match '\A-+(?:init-slot|phase)' })
    if (!$reserved.Count) { return $null }
    if ($Arguments.Count -ne 2) { throw 'Use only --init-slot=<label> --phase=<phase>, in that order.' }
    $label = [regex]::Match($Arguments[0], '\A--init-slot=([a-z][a-z0-9]*(?:-[a-z0-9]+)*)\z')
    $phase = [regex]::Match($Arguments[1], '\A--phase=(empty|cache-only|missing-archive)\z')
    if (!$label.Success -or $label.Groups[1].Length -gt 24 -or !$phase.Success) {
        throw 'Use only --init-slot=<label> --phase=<phase>, in that order.'
    }
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
        throw 'Allocate without an active validation slot.'
    }
    return [pscustomobject]@{Label=$label.Groups[1].Value;Phase=$phase.Groups[1].Value}
}
$allocation = Get-ValidationAllocationRequest $taskArgs
if ($allocation) {
    $previousModules = [Environment]::GetEnvironmentVariable('PSModulePath','Process')
    try {
        . "$PSScriptRoot/workspace.ps1"
        New-ValidationSlot $allocation.Label $allocation.Phase
    } finally {
        [Environment]::SetEnvironmentVariable('PSModulePath',($previousModules ?? [NullString]::Value),'Process')
    }
    return
}
$Offline = $taskArgs -contains '--offline'
if ($taskArgs -cmatch '^(-P|-F|--project(=|$)|--file(=|$))') { throw 'This launcher chooses the project folder. Drop -P, -F, --project and --file.' }
. "$PSScriptRoot/windows/archives.ps1"
. "$PSScriptRoot/workspace.ps1"
Assert-ValidationXmakeArguments $taskArgs
. "$PSScriptRoot/windows/toolchain.ps1"
$runXmake = {
    $cache = "$data/cache/downloads"
    [void][IO.Directory]::CreateDirectory($cache)
    Install-ToolPackage xmake
    $previousGlobal = $env:XMAKE_GLOBALDIR
    $previousConfig = $env:XMAKE_CONFIGDIR
    Push-Location -LiteralPath $root
    try {
        $env:XMAKE_GLOBALDIR = "$data/cache/xmake"
        $env:XMAKE_CONFIGDIR = "$data/build/xmake"
        $xmake = Join-Path $paths.xmake $toolPackages.xmake.Probe
        # Without -P, Xmake takes the outermost xmake.lua above the folder, so a nested checkout would run the outer one.
        $project = "$(& $xmake l -P $root -c 'print(os.projectdir())')".Trim()
        if ($LASTEXITCODE -or !$project -or [IO.Path]::GetFullPath($project) -ne $root) {
            throw "Xmake would use project folder '$project', not this checkout '$root'."
        }
        & $xmake ws -P $root @taskArgs
        if ($LASTEXITCODE) { throw "Xmake task failed with exit code $LASTEXITCODE" }
    } finally {
        $env:XMAKE_GLOBALDIR = $previousGlobal
        $env:XMAKE_CONFIGDIR = $previousConfig
        Pop-Location
    }
}
if ($null -ne $validationSlot) {
    # Includes archive bootstrap: tar/curl/Xmake/pwsh inherit selected process temp and paths.
    Invoke-InWorkspace -ToolBootstrap $runXmake
} else {
    & $runXmake
}
