#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{}, [switch] $Compatibility)
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'build-consumers-built inherits the launcher offline setting and takes no other inputs.' }
if (!$Compatibility) { $Offline = $true }
. "$PSScriptRoot/../build-selection.ps1"
$suite = Read-BuildSuite $PSScriptRoot
$progress = Get-BuildProgress $suite.Root $CaseId
$selected = @($suite.Cases | Where-Object { !$CaseId -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "Unknown case $($suite.Name)/$CaseId in $PSScriptRoot/suite.psd1" }

$toolsDirectory = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$toolsDirectory/consumers.ps1"
. "$toolsDirectory/workspace.ps1"
if ($null -ne $validationSlot) { throw 'build-consumers-built requires the primary workspace.' }
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/addons/scripts.ps1"
$list = Get-ConsumerList
$inventory = Get-Inventory
$expected = @($inventory.Suites | Where-Object Id -ceq 'consumers-built' | ForEach-Object Cases)
$problems = @(Compare-Cases $expected $suite.Cases.Id)
if ($problems -or $suite.Cases[0].Id -cne 'artifacts-current') {
    throw "build-consumers-built requires artifacts-current first and all seven checks: $($problems -join ', ')"
}
$productFindings = @(Test-Products $root $list $inventory)
if ($productFindings.Count) { throw ($productFindings -join [Environment]::NewLine) }
$exports = "$data/exports"
. "$PSScriptRoot/fixtures.ps1"

# Cargo decides whether both programs are current. Keep the original launcher flags.
Invoke-InWorkspace {
    $cargo = @('build', '--locked', '--package', 'wreckshop', '--package', 'wreckshop-worker')
    if ($Offline) { $cargo += '--offline' }
    Invoke-LoggedCargo $cargo
} | Out-Host
$worker = "$data/build/debug/wreckshop-worker.exe"
$program = "$data/build/debug/wreckshop.exe"

$parent = Join-Path $data 'tmp'
Assert-ValidationDirectory $parent
$fixture = Join-Path $parent "r0-built-$([guid]::NewGuid().ToString('N'))"
if (Test-Path -LiteralPath $fixture) { throw "Fixture already exists: $fixture" }
[void][IO.Directory]::CreateDirectory($fixture)
if ($progress) { $progress.Scratch = 'tmp/' + [IO.Path]::GetFileName($fixture) }
$results = @()
$failed = @()
# A focused request must still prove artifact freshness. Only requested cases earn credit.
$sequence = @($suite.Cases[0]) + @($selected | Where-Object Id -cne 'artifacts-current')
foreach ($entry in $sequence) {
    $scratch = Join-Path $fixture $entry.Id
    [void][IO.Directory]::CreateDirectory($scratch)
    try {
        $findings = @(& $entry.File | Where-Object { $_ })
        if ($findings.Count) { throw ($findings -join [Environment]::NewLine) }
        if ($entry.Id -cin $selected.Id) {
            if ($progress) { $progress.Observed.Add($entry.Id) }
            $results += [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
            if ($Compatibility) { Write-Output "PASS $($entry.Id)" }
        }
    } catch {
        $failed += "$($suite.Name)/$($entry.Id) [$($entry.File)] $($_.Exception.Message)"
        if ($Compatibility) { Write-Output "FAIL $($entry.Id)" }
        if ($entry.Id -ceq 'artifacts-current') { break }
    }
}
if ($failed) { throw "R0 built checks failed in $fixture`n$($failed -join "`n")" }
$problems = @(Compare-Cases $selected.Id $results.Id)
if ($problems) { throw "R0 built checks failed: $($problems -join ', ')" }
Assert-ValidationDirectory $fixture
$item = Get-Item -LiteralPath $fixture
if ($item.Parent.FullName -ne [IO.Path]::GetFullPath($parent) -or $item.Name -cnotmatch '^r0-built-[0-9a-f]{32}$') {
    throw "Refusing to remove unverified fixture: $fixture"
}
Remove-Item -LiteralPath $item.FullName -Recurse -Force
if (!$Compatibility) {
    [pscustomobject]@{
        Suite = $suite.Name
        Scope = if ($CaseId) { 'case' } else { 'suite' }
        Result = 'pass'
        Cases = $results
    }
}
