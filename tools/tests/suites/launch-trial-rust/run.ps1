#Requires -Version 7.2
# Master input: @{ Offline = $true }. An exact case includes its role.
# The legacy launcher always selects one explicit role and retains its original output.
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyOutput)
$ErrorActionPreference = 'Stop'
$tools = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
$repo = Split-Path -Parent $tools
$source = Join-Path $PSScriptRoot 'suite.psd1'
$selector = 'launch-trial-rust'
$focused = $PSBoundParameters.ContainsKey('CaseId')
if ($focused) { $selector += "/$CaseId" }
. "$tools/tests/suite-registry.ps1"
. "$PSScriptRoot/harness.ps1"

try {
    $registered = Read-RegisteredSuite $PSScriptRoot
    $plan = Resolve-SuiteSelection @($registered) @($selector)
    if ($focused) { $source = $plan.Cases[0].File }
    if (@($Inputs.psbase.Keys | Where-Object { $_ -cnotin 'Offline','Role' }).Count -or
        $Inputs.Offline -isnot [bool] -or !$Inputs.Offline) {
        throw 'Use offline test-live-trial-rust with an exact selected role.'
    }
    $roles = @('client','server','incompatible-client')
    if ($LegacyOutput -or $Inputs.ContainsKey('Role')) {
        if ($Inputs.Role -isnot [string] -or $Inputs.Role -cnotin $roles) {
            throw 'Use offline test-live-trial-rust with an exact selected role.'
        }
        if (!$LegacyOutput -and !$focused) {
            throw 'The registered suite covers all three roles. For one role use test-live-trial-rust or select an exact case.'
        }
    }
    if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
        $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
        throw 'Selected gameplay Rust tests require the primary Windows x64 target.'
    }
    $inventory = Import-PowerShellDataFile -LiteralPath "$tools/tests/expected.psd1"
    $buildRoot = Join-Path $repo '.data/build'
    $batches = [ordered]@{}
    $completed = [Collections.Generic.List[object]]::new()
    $index = 0
    # Validate all pinned names and the registry order before invoking any harness.
    foreach ($expectedRole in $roles) {
        $request = Get-TrialRustSelection $expectedRole $Inputs.Offline $inventory $buildRoot
        $sources = [ordered]@{}
        foreach ($expectedTest in $request.Cases) {
            $id = $expectedRole + '-' + $expectedTest.Split(':')[-1].Replace('_','-')
            $entry = $registered.Cases[$index]
            $index++
            if (!$entry -or $entry.Id -cne $id -or $entry.File -cne (Join-Path $PSScriptRoot "cases/$id.ps1")) {
                throw "Missing or displaced registered Rust test $id in $PSScriptRoot/suite.psd1."
            }
            if ($focused -and $id -cne $CaseId) { continue }
            if ($Inputs.ContainsKey('Role') -and $expectedRole -cne $Inputs.Role) { continue }
            $selector = "launch-trial-rust/$id"
            $source = $entry.File
            $test = & $source
            if (!$?) { throw "Rust selector exited unsuccessfully for $expectedTest." }
            if ($test -isnot [string] -or $test -cne $expectedTest) { throw "Wrong exact Rust selector for $expectedTest." }
            $sources.Add($test, [pscustomobject]@{
                Id = $entry.Id; File = $entry.File; NativeTest = $test
                NativeSource = Get-TrialRustSource $repo $test
            })
        }
        if ($sources.Count) {
            $request.Cases = @($sources.Keys)
            $request.Sources = $sources
            $batches[$expectedRole] = $request
        }
    }
    if ($index -ne $registered.Cases.Count -or !$batches.Count) {
        throw "Extra Rust selectors or no match for the selected role in $PSScriptRoot/suite.psd1."
    }

    $previousModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
    try {
        . "$tools/workspace.ps1"
        Assert-ValidationMain
        . "$tools/windows/toolchain.ps1"
        . "$tools/live/roles.ps1"
        foreach ($role in $batches.Keys) {
            if (!$focused) {
                $selector = "launch-trial-rust/$role"
                $source = Join-Path $PSScriptRoot 'harness.ps1'
            }
            Invoke-TrialRustBatch $role $batches[$role] | ForEach-Object {
                if ($LegacyOutput) { $_ } else { $_ | Out-Host }
            }
            # Confirm-TrialRustOutput requires every exact name once and a matching terminal summary.
            foreach ($entry in $batches[$role].Sources.Values) {
                $completed.Add([pscustomobject]@{
                    Id = $entry.Id; File = $entry.File; Result = 'pass'
                    NativeTest = $entry.NativeTest; NativeSource = $entry.NativeSource
                })
            }
        }
    } finally {
        [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process')
    }
    if (!$LegacyOutput) {
        $result = [pscustomobject]@{
            Suite = $registered.Name
            Scope = if ($focused) { 'case' } else { 'suite' }
            Result = 'pass'
            Cases = $completed.ToArray()
        }
        Assert-SuiteResult -Plan $plan -Result $result
        $result
    }
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
catch { throw "$selector [$source] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)" }
