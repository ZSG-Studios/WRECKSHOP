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
    # A slot named admission takes the ledger lock twice. Lifecycle is the ledger directory.
    if ($label.Groups[1].Value -cin 'admission','lifecycle') {
        throw 'Reserved validation slot label. Choose a label other than admission or lifecycle.'
    }
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
        throw 'Allocate without an active validation slot.'
    }
    return [pscustomobject]@{Label=$label.Groups[1].Value;Phase=$phase.Groups[1].Value}
}
# workspace.ps1 restricts module lookup for the full operation, including recovery.
$previousModules = [Environment]::GetEnvironmentVariable('PSModulePath','Process')
try {
if ($taskArgs | Where-Object { $_ -cmatch '\A--(?:recover-slot|scope-sha256)' }) {
    if ($taskArgs.Count -ne 2 -or $taskArgs[0] -cnotmatch '\A--recover-slot=([a-z][a-z0-9-]{0,23})\z') {
        throw 'Use --recover-slot=<label> --scope-sha256=<digest>'
    }
    $recoverSlot = $Matches[1]
    if ($taskArgs[1] -cnotmatch '\A--scope-sha256=([A-F0-9]{64})\z' -or
        $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
        throw 'Recovery requires the exact scope SHA and no selected slot in the caller'
    }
    $recoverSha = $Matches[1]
    . "$PSScriptRoot/workspace.ps1"
    Assert-ValidationMain
    . "$PSScriptRoot/windows/validation-lifecycle.ps1"
    Repair-SlotLifecycle $root $recoverSlot $recoverSha
    return
}
$lastCount = @($taskArgs -ceq '--last-consumer').Count
if ($lastCount) {
    if ($lastCount -ne 1 -or !$env:WRECKSHOP_VALIDATION_SLOT) { throw 'Last consumer requires one selected validation slot' }
    $taskArgs = @($taskArgs -cne '--last-consumer')
}
$allocation = Get-ValidationAllocationRequest $taskArgs
if ($allocation) {
    . "$PSScriptRoot/workspace.ps1"
    Assert-ValidationMain
    $slotParent = Join-Path $defaultData 'tmp'
    Assert-ValidationDirectory $slotParent -AllowMissing
    [void][IO.Directory]::CreateDirectory($slotParent)
    Assert-ValidationDirectory $slotParent
    if (Test-Path -LiteralPath (Join-Path $slotParent "validation-$($allocation.Label)")) { throw 'Validation slot already exists' }
    if ($env:WRECKSHOP_VALIDATION_PEAK_BYTES -cnotmatch '\A[1-9][0-9]*\z' -or
        $env:WRECKSHOP_VALIDATION_FLOOR_BYTES -cnotmatch '\A[0-9]+\z') { throw 'Set explicit slot peak and floor bytes' }
    . "$PSScriptRoot/windows/validation-lifecycle.ps1"
    $ledger = Get-SlotLifecycleRoot $root
    $allocationLock = Open-SlotLock (Join-Path $ledger "$($allocation.Label).lock")
    try {
        Register-SlotLifecycle $root $allocation.Label $env:WRECKSHOP_VALIDATION_JOB ([long]$env:WRECKSHOP_VALIDATION_PEAK_BYTES) ([long]$env:WRECKSHOP_VALIDATION_FLOOR_BYTES) $allocation.Phase $env:WRECKSHOP_VALIDATION_SCOPE_SHA256
        New-ValidationSlot $allocation.Label $allocation.Phase
    } finally { $allocationLock.Dispose() }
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
        # An invoking script can shadow the engine-maintained native status.
        $probeExit = $global:LASTEXITCODE
        if ($probeExit -isnot [int] -or $probeExit -ne 0 -or !$project -or [IO.Path]::GetFullPath($project) -ne $root) {
            throw "Xmake would use project folder '$project', not this checkout '$root'."
        }
        & $xmake ws -P $root @taskArgs
        $taskExit = $global:LASTEXITCODE
        if ($taskExit -isnot [int]) { throw 'Xmake task returned no native exit code.' }
        if ($taskExit -ne 0) { throw "Xmake task failed with exit code $taskExit" }
    } finally {
        $env:XMAKE_GLOBALDIR = $previousGlobal
        $env:XMAKE_CONFIGDIR = $previousConfig
        Pop-Location
    }
}
if ($null -ne $validationSlot) {
    # Includes archive bootstrap: tar/curl/Xmake/pwsh inherit selected process temp and paths.
    . "$PSScriptRoot/windows/validation-lifecycle.ps1"
    Invoke-SlotConsumer $root $validationSlot $env:WRECKSHOP_VALIDATION_JOB {
        if ($taskArgs.Count -eq 2 -and $taskArgs[0] -ceq '--offline' -and $taskArgs[1] -cin @('test-live-variants','test-live-fixtures')) {
            . "$PSScriptRoot/tests/multiplayer/fixture-slot.ps1"
            Invoke-FixtureSlot $taskArgs[1] $runXmake
        } else {
            Invoke-InWorkspace -ToolBootstrap $runXmake
        }
    } -Last:([bool]$lastCount)
} else {
    & $runXmake
}
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath',($previousModules ?? [NullString]::Value),'Process')
}
