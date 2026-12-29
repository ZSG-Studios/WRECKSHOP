#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{}, [switch] $Compatibility)
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'build-consumers takes no external inputs.' }
. "$PSScriptRoot/../build-selection.ps1"
$suite = Read-BuildSuite $PSScriptRoot
$progress = Get-BuildProgress $suite.Root $CaseId
$selected = @($suite.Cases | Where-Object { !$CaseId -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "Unknown case $($suite.Name)/$CaseId in $PSScriptRoot/suite.psd1" }

$toolsDirectory = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$toolsDirectory/consumers.ps1"
. "$toolsDirectory/workspace.ps1"
. "$PSScriptRoot/fixtures.ps1"
if ($null -ne $validationSlot) { throw 'build-consumers requires the primary workspace.' }

$liveList = Get-ConsumerList
$liveInventory = Get-Inventory
$expected = @($liveInventory.Suites | Where-Object Id -ceq 'consumers' | ForEach-Object Cases)
$problems = @(Compare-Cases $expected $suite.Cases.Id)
if ($problems) { throw "build-consumers declaration differs from inventory: $($problems -join ', ')" }
Resolve-ConsumerResult $root $liveList $liveInventory
$problems = @(Compare-Consumers $root $liveList $liveInventory)
if ($problems) { throw "R0 findings:`n$($problems -join "`n")" }

$fixtureParent = Join-Path $data 'tmp'
Assert-ValidationDirectory $fixtureParent -AllowMissing
[void][IO.Directory]::CreateDirectory($fixtureParent)
Assert-ValidationDirectory $fixtureParent
$fixture = Join-Path $fixtureParent "r0-$([guid]::NewGuid().ToString('N'))"
if (Test-Path -LiteralPath $fixture) { throw "Fixture already exists: $fixture" }
[void][IO.Directory]::CreateDirectory($fixture)
if ($progress) { $progress.Scratch = 'tmp/' + [IO.Path]::GetFileName($fixture) }
$sources = @(Get-CheckoutFiles $root)
$results = @()
$failed = @()
foreach ($entry in $selected) {
    $name = $entry.Id
    try {
        & $entry.File (New-Copy $name) (New-ControlList) | Out-Host
        if ($progress) { $progress.Observed.Add($name) }
        if ($Compatibility) { Write-Output "PASS $name" }
        $results += [pscustomobject]@{ Id = $name; File = $entry.File; Result = 'pass' }
    } catch {
        $failed += "$($suite.Name)/$name [$($entry.File)] $($_.Exception.Message)"
        if ($Compatibility) { Write-Output "FAIL $name" }
    }
}
if ($failed) { throw "R0 controls failed in $fixture`n$($failed -join "`n")" }
$problems = @(Compare-Cases $selected.Id $results.Id)
if ($problems) { throw "R0 controls failed: $($problems -join ', ')" }
$item = Get-Item -LiteralPath $fixture
if ($item.Parent.FullName -ne [IO.Path]::GetFullPath($fixtureParent) -or
    $item.Name -cnotmatch '^r0-[0-9a-f]{32}$' -or
    ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Refusing to remove unverified fixture: $fixture"
}
Remove-Item -LiteralPath $item.FullName -Recurse -Force

if ($Compatibility) {
    Write-Output "R0 light checks verified: $($results.Count) of $($expected.Count) controls."
    foreach ($check in $liveList.Heavy) { Write-Output "$($check.State.ToUpperInvariant()): $($check.Id) (consumers-built suite)" }
    return
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = $results
}
