#Requires -Version 7.2
[CmdletBinding()]
param(
    [string] $CaseId,
    [hashtable] $Inputs = @{}
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$manifest = Read-RegisteredSuite -SuiteRoot $PSScriptRoot
$suiteName = 'build-validation-lifecycle'
if ($manifest.Name -cne $suiteName -or $manifest.Cases.Count -ne 16) {
    throw "Invalid $suiteName registration in $PSScriptRoot/suite.psd1"
}
foreach ($entry in $manifest.Cases) {
    if ($entry.File -cne [IO.Path]::Combine($manifest.Root, 'cases', "$($entry.Id).ps1")) {
        throw "Invalid $suiteName case $($entry.Id) in $PSScriptRoot/suite.psd1 ($($entry.File))"
    }
}
$selected = @($manifest.Cases)
if ($PSBoundParameters.ContainsKey('CaseId')) {
    $selected = @($selected | Where-Object Id -CEQ $CaseId)
    if ($selected.Count -ne 1) { throw "Unknown $suiteName case '$CaseId' in $PSScriptRoot/suite.psd1" }
}
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw "$suiteName uses only its own synthetic inputs." }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    throw "$suiteName requires the Windows x64 primary workspace."
}
$toolsRoot = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$PSScriptRoot/cleanup.ps1"
$parent = [IO.Path]::GetFullPath("$toolsRoot/..")
foreach ($name in '.data', 'tmp') {
    $null = Assert-FixtureItem $parent
    $parent = Join-Path $parent $name
    [void][IO.Directory]::CreateDirectory($parent)
}
$null = Assert-FixtureItem $parent
$runRoot = Join-Path $parent ("slot-suite-" + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $runRoot -ErrorAction Stop)
$null = Assert-FixtureItem $runRoot
if ($progress) { $progress.Scratch = 'tmp/' + [IO.Path]::GetFileName($runRoot) }
foreach ($entry in $selected) {
    $source = $entry.File
    $fixtureTmp = Join-Path $runRoot $entry.Id
    try {
        [void](New-Item -ItemType Directory -Path $fixtureTmp -ErrorAction Stop)
        $null = Assert-FixtureItem $fixtureTmp
        $message = & {
            $fixturePayload = @()
            $fixtureJunction = $null
            $rows = @(. $source)
            if ($rows.Count -ne 1 -or $rows[0] -isnot [string] -or !$rows[0].StartsWith('PASS ')) {
                throw "Expected exactly one case verdict, received $($rows.Count)."
            }
            if ($fixturePayload.Count) { Complete-FixturePayload }
            $rows[0]
        }
        [pscustomobject]@{ Id = $entry.Id; File = $source; Result = 'pass'; Message = $message }
    } catch {
        throw "$suiteName/$($entry.Id) [$source] $($_.Exception.Message) (evidence $fixtureTmp)"
    }
}
