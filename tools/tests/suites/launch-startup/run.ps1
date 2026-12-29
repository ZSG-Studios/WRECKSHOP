#Requires -Version 7.2
# Inputs are the built client command (Program), Cargo tree lines (Dependencies)
# and the isolated disposable directory (Work) for this run.
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})

$ErrorActionPreference = 'Stop'
$tests = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
$toolsDirectory = Split-Path -Parent $tests
$root = Split-Path -Parent $toolsDirectory
$focused = $PSBoundParameters.ContainsKey('CaseId')
$previousModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    . "$tests/suite-registry.ps1"
    $manifest = Read-RegisteredSuite $PSScriptRoot
    $selected = @($manifest.Cases)
    if ($focused) {
        $selected = @($manifest.Cases | Where-Object { $_.Id -ceq $CaseId })
        if ($selected.Count -ne 1) { throw "Unknown launch-startup/$CaseId in suite.psd1" }
    }
    if (!$IsWindows) { throw 'The leftover process check needs a Linux method before this can run there.' }
    [string[]] $Program = $Inputs.Program
    [string[]] $Dependencies = $Inputs.Dependencies
    [string] $Work = $Inputs.Work
    if (!$Program.Count -or [string]::IsNullOrWhiteSpace($Program[0]) -or !$Dependencies.Count -or
        [string]::IsNullOrWhiteSpace($Work)) { throw 'Supply Program, Dependencies and a new Work folder.' }
    . "$toolsDirectory/discovery.ps1"
    $inventory = Get-Inventory
    $suite = $inventory.Suites | Where-Object Id -ceq 'startup'
    $expected = @($suite.Pass) + @($suite.Refused) + @($suite.Control)
    # Keep the independent startup register and the original language-derived coverage.
    $catalog = @($inventory.Languages | ForEach-Object { "catalog-movement-$_" })
    $problems = @(
        Compare-Cases $expected $manifest.Cases.Id
        Compare-Cases $catalog @($manifest.Cases.Id -clike 'catalog-movement-*')
    )
    if ($problems) { throw "suite.psd1 differs from the startup inventory. $($problems -join ', ')" }
    Add-Type -Path "$tests/ProcessTree.cs"
    . "$PSScriptRoot/helpers.ps1"
    # A batch can pass one Work root to several disjoint case selectors.
    if ($focused) { $Work = Join-Path $Work $CaseId }
    if (Test-Path -LiteralPath $Work) { throw "Work folder already exists: $Work" }
    $Work = (New-Item -ItemType Directory -Path $Work -ErrorAction Stop).FullName

    $completed = @()
    $failed = @()
    foreach ($entry in $selected) {
        $name = $entry.Id
        $source = $entry.File
        try {
            # Keep process output separate from each case's package or empty-directory fixture.
            $caseOutput = @{ Directory = [IO.Directory]::CreateDirectory("$Work/launches/$name").FullName; Launches = 0 }
            $observed = @(& $source $name)
            if (!$?) { throw 'Startup case exited unsuccessfully.' }
            if ($observed.Count -ne 1 -or $observed[0] -isnot [string] -or $observed[0] -cne $name) {
                throw 'Missing or unexpected case completion'
            }
            $completed += [pscustomobject]@{ Id = $name; File = $source; Result = 'pass' }
            Write-Host "PASS $name"
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
            throw
        } catch {
            $failed += "$name [$source]"
            Write-Host "FAIL $name"
            Write-Host "launch-startup/$name [$source] $($_.Exception.Message)"
        }
    }
    if ($failed) { throw "Startup checks failed: launch-startup/$($failed -join ', launch-startup/')" }
    $scope = if ($focused) { 'case' } else { 'suite' }
    if (!$focused) { Write-Host "Startup verified: $($completed.Count) of $($expected.Count) cases." }
    [pscustomobject]@{ Suite = 'launch-startup'; Scope = $scope; Result = 'pass'; Cases = $completed }
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
    throw
} catch {
    $selection = if ($focused) { $CaseId } else { 'suite' }
    throw "launch-startup/$selection [$PSCommandPath] $($_.Exception.Message)"
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process')
}
