#Requires -Version 7.2
[CmdletBinding()]
param(
    [string] $CaseId,
    [hashtable] $Inputs = @{},
    # Internal compatibility options supplied by tools/tests/target.ps1.
    [switch] $Legacy, [switch] $SourceOnly, [string] $Work
)
$ErrorActionPreference = 'Stop'
$single = $PSBoundParameters.ContainsKey('CaseId')
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'build-target takes no external inputs.' }
if (($Work -or $SourceOnly) -and !$Legacy) { throw 'Use the target entry point for worker or source-only mode.' }
$toolsDirectory = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
# Restrict tool lookup for the entire operation, then restore the calling master.
$callerModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    . "$toolsDirectory/discovery.ps1"
    . "$toolsDirectory/tests/suite-registry.ps1"

    $manifest = Read-RegisteredSuite $PSScriptRoot
    $inventory = Get-Inventory
    $sourceIds = @($inventory.Suites | Where-Object Id -ceq 'target-source' | ForEach-Object Cases)
    $installedIds = @($inventory.Suites | Where-Object Id -ceq 'target-installed' | ForEach-Object Cases)
    # Keep the source-only boundary independent of the expected case lists.
    $installed = 'installed-files', 'installed-names', 'compiler-host', 'graph', 'graph-steam', 'program-host', 'program-worker'
    $problems = @(
        Compare-Cases $installedIds $installed
        Compare-Cases $sourceIds @($manifest.Cases.Id | Where-Object { $_ -cnotin $installed })
        Compare-Cases ($sourceIds + $installedIds) $manifest.Cases.Id
    )
    if ($manifest.Name -cne 'build-target' -or !$sourceIds.Count -or !$installedIds.Count -or $problems) {
        throw "Target inventory differs from suite.psd1. $($problems -join ', ')"
    }
    foreach ($entry in $manifest.Cases) {
        if ($entry.File -cne [IO.Path]::GetFullPath("$PSScriptRoot/cases/$($entry.Id).ps1")) {
            throw "Wrong build-target file for $($entry.Id)."
        }
    }
    $selected = @($manifest.Cases | Where-Object { !$SourceOnly -or $_.Id -cin $sourceIds })
    $expected = if ($SourceOnly) { $sourceIds } else { $sourceIds + $installedIds }
    if ($single) {
        $selected = @($selected | Where-Object Id -ceq $CaseId)
        if ($selected.Count -ne 1) { throw "Unknown build-target case '$CaseId'." }
        $expected = @($CaseId)
    }

    . "$toolsDirectory/workspace.ps1"
    if ($Work) {
        if (!$targetExamples) { throw 'Missing target worker fixture values.' }
        . "$PSScriptRoot/worker.ps1"
        return
    }

    $parent = [IO.Directory]::CreateDirectory("$data/tmp").FullName
    $fixture = Join-Path $parent "target-$([guid]::NewGuid().ToString('N'))"
    [void](New-Item -ItemType Directory -Path $fixture -ErrorAction Stop)
    $progress = Get-Variable -Name verificationProgress -ValueOnly -ErrorAction Ignore
    if ($Legacy -or $progress -isnot [hashtable] -or $progress.Root -cne $manifest.Root -or
        $progress.CaseId -cne $CaseId) { $progress = $null }
    foreach ($folder in 'taken', 'results') { [void][IO.Directory]::CreateDirectory("$fixture/$folder") }
    $options = @('-NoProfile', '-NonInteractive', '-File', "$toolsDirectory/tests/target.ps1", '-Work', $fixture)
    if ($SourceOnly) { $options += '-Source' }
    if ($single) { $options += '-CaseId', $CaseId }
    $workers = [Math]::Min(8, $selected.Count)
    $failed = @(1..$workers | ForEach-Object -ThrottleLimit 8 -Parallel {
        $output = @(pwsh @using:options 2>&1)
        if ($LASTEXITCODE) { "helper $_ ended with $LASTEXITCODE $output" }
    })
    $executed = @()
    $rows = @()
    foreach ($entry in $selected) {
        $name = $entry.Id
        $verdict = @('pass', 'fail' | Where-Object { Test-Path -LiteralPath "$fixture/results/$name.$_" })
        if ($verdict.Count -ne 1) { $failed += "$name left $($verdict.Count) results"; continue }
        $status = $verdict[0]
        $message = "$($status.ToUpperInvariant()) $name"
        $lines = [IO.File]::ReadAllLines("$fixture/results/$name.$status")
        if ($Legacy) {
            Write-Output $message
            $lines | Write-Output
        } else {
            Write-Host $message
            foreach ($line in $lines) { Write-Host $line }
        }
        if ($status -cne 'pass') { $failed += $name }
        elseif ($progress) { $progress.Observed.Add($name) }
        $executed += $name
        $rows += [pscustomobject]@{ Id = $name; File = $entry.File; Result = $status }
    }
    $problems = @(Compare-Cases $expected $executed)
    if ($failed -or $problems) {
        throw "Target checks failed: $(@($failed) + $problems -join ', '). Evidence in $fixture"
    }
    # Only disposable, successful fixture data is released. Workers never remove the shared root.
    $owner = Get-Item -LiteralPath $fixture -Force
    if ($owner.Parent.FullName -ine $parent -or $owner.Name -cnotmatch '\Atarget-[a-f0-9]{32}\z' -or
        ($owner.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Target fixture ownership changed.' }
    Remove-Item -LiteralPath $fixture -Recurse -Force
    if ($Legacy -and $single) {
        Write-Output "LLVM target case verified: $CaseId."
    } elseif ($Legacy) {
        Write-Output "LLVM target verified: $($executed.Count) of $($expected.Count) cases$(if ($SourceOnly) { ', source only' })."
    } else {
        [pscustomobject]@{
            Suite = $manifest.Name
            Scope = if ($single) { 'case' } else { 'suite' }
            Result = 'pass'
            Cases = $rows
        }
    }
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($callerModules ?? [NullString]::Value), 'Process')
}
