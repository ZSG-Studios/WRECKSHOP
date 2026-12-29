#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'build-website takes no inputs.' }
if ($PSBoundParameters.ContainsKey('CaseId') -and !$CaseId) { throw 'An empty website case is invalid.' }
$callerModules = [Environment]::GetEnvironmentVariable('PSModulePath','Process')
try {
    . "$PSScriptRoot/../../suite-runner.ps1"
    . "$PSScriptRoot/checks.ps1"
    $selection = Get-WebsiteSelection $CaseId
    $tools = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
    . "$tools/workspace.ps1"
    if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or $null -ne $validationSlot) {
        throw 'build-website requires a primary Windows x64 workspace.'
    }
    . "$tools/discovery.ps1"
    . "$tools/website/build.ps1"
    $outputRoot = New-VerificationRun -Area testing -DataRoot $data
    $progress = Get-BuildProgress $selection.Root $selection.CaseId
    if ($progress) { $progress.Scratch = [IO.Path]::GetFileName($outputRoot) }
    $dist = $null
    $pages = @()
    if ($CaseId -cne 'missing-lock-receipt') {
        $inputsToHash = @(Get-WebsiteInputs)
        $before = Get-InputHashes $root $inputsToHash
        $lock = $before['website/package-lock.json']
        $site = Invoke-InWorkspace {
            New-WebsiteDistribution $outputRoot (Join-Path $outputRoot 'logs') $lock $true
        }
        $dist = $site.Dist
        $pages = @(Get-WebsitePages $dist)
        $state = Get-ResultState $root $before $inputsToHash
        if ($state -cne 'current') { throw "Website inputs changed during build: $state" }
    }
    Invoke-WebsiteChecks -Dist $dist -Pages $pages -OutputRoot $outputRoot -Selection $selection -Progress $progress
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($callerModules ?? [NullString]::Value), 'Process')
}
