#Requires -Version 7.2
. "$PSScriptRoot/suite-registry.ps1"

function New-VerificationRun([ValidateSet('testing','validation')][string] $Area, [string] $DataRoot) {
    # The legacy discovery runner clears the slot variable for its *synthetic* children.
    # Its original workspace has already resolved the registered slot in that case.
    if (!$DataRoot) {
        $oldModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
        try {
            . "$PSScriptRoot/../workspace.ps1"
            $DataRoot = $data
        } finally {
            [Environment]::SetEnvironmentVariable('PSModulePath', ($oldModules ?? [NullString]::Value), 'Process')
        }
    }
    $parent = Join-Path $DataRoot "$Area/verification"
    Assert-ValidationDirectory $parent -AllowMissing
    [void][IO.Directory]::CreateDirectory($parent)
    Assert-ValidationDirectory $parent
    $name = [guid]::NewGuid().ToString('N')
    (New-Item -Path $parent -Name $name -ItemType Directory -ErrorAction Stop).FullName
}

function Invoke-RegisteredSuite {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $SuiteRoot,
        [string] $CaseId,
        [hashtable] $Inputs = @{},
        [switch] $ContinueOnFailure,
        [switch] $LegacyRows
    )
    $ErrorActionPreference = 'Stop'
    $registration = Read-RegisteredSuite $SuiteRoot
    $selector = $registration.Name
    if ($CaseId) { $selector += "/$CaseId" }
    $selection = Resolve-SuiteSelection -Suites @($registration) -Selectors @($selector)
    $workspaceData = if ($registration.Name -ceq 'discovery') { $data }
    $outputRoot = New-VerificationRun -Area testing -DataRoot $workspaceData
    # Only attach partial progress to this exact outer coordinator, never to nested fixtures.
    $progress = Get-Variable -Name verificationProgress -ValueOnly -ErrorAction Ignore
    if ($progress -isnot [hashtable] -or $progress.Root -cne $selection.Root -or $progress.CaseId -cne $selection.CaseId) {
        $progress = $null
    } else { $progress.Scratch = [IO.Path]::GetFileName($outputRoot) }
    $completed = [Collections.Generic.List[object]]::new()
    $failures = [Collections.Generic.List[string]]::new()
    foreach ($entry in $selection.Cases) {
        $source = $entry.File
        $identity = "$($selection.Name)/$($entry.Id) [$source]"
        try {
            $directory = (New-Item -Path $outputRoot -Name $entry.Id -ItemType Directory -ErrorAction Stop).FullName
            # Assertion scripts throw on failure. Their diagnostic output is never verdict evidence.
            $diagnostics = & $source -Inputs (Copy-VerificationValue $Inputs) -CaseRoot $directory
            if (!$?) { throw 'Case script failed.' }
            foreach ($line in $diagnostics) {
                if ($line -isnot [string]) { throw 'Unexpected case output. Use assertions and host diagnostics.' }
                Write-Host "[$($selection.Name)/$($entry.Id)] $line"
            }
            $completed.Add([pscustomobject]@{ Id = $entry.Id; File = $source; Result = 'pass' })
            if ($progress) { $progress.Observed.Add($entry.Id) }
            if ($LegacyRows) { "PASS $($entry.Id)" }
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch {
            $failure = "$identity $($_.Exception.Message)"
            if ($LegacyRows) { "FAIL $($entry.Id) $failure" }
            if (!$ContinueOnFailure) { throw $failure }
            $failures.Add($failure)
        }
    }
    if ($failures.Count) { throw ($failures -join [Environment]::NewLine) }
    $verdict = [pscustomobject]@{
        Suite = $selection.Name
        Scope = if ($CaseId) { 'case' } else { 'suite' }
        Result = 'pass'
        Cases = $completed.ToArray()
    }
    Assert-SuiteResult $selection $verdict
    $verdict
}
