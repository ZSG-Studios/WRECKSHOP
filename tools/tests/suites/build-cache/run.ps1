#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'build-cache takes no external inputs.' }
. "$PSScriptRoot/../build-selection.ps1"
$expected = 'workspace-packer','steam-catalog','guest-tool-failure','managed-packer-inputs',
    'runtime-rename','index-only-diff','guest-wire-order','guest-abi-inputs'
$null = Read-BuildSuite $PSScriptRoot $expected
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
    throw 'Run build-cache on the primary Windows x64 workspace.'
}

$previousModules = $env:PSModulePath
try {
    . "$PSScriptRoot/../../../workspace.ps1"
    Assert-ValidationMain
    . "$PSScriptRoot/../../../addons/build.ps1"
    . "$PSScriptRoot/../../suite-runner.ps1"
    . "$PSScriptRoot/../discovery/helpers.ps1"
    . "$PSScriptRoot/fixtures.ps1"
    $cacheCheckout = $root
    Invoke-RegisteredSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process')
}
