#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyOutput)
$ErrorActionPreference = 'Stop'
if ($Inputs.Count) { throw 'launch-trial-closure accepts only its fixed fixtures.' }
if ($PSBoundParameters.ContainsKey('CaseId') -and (!$CaseId -or $LegacyOutput)) {
    throw "Invalid launch-trial-closure/$CaseId in $PSScriptRoot/suite.psd1"
}
. "$PSScriptRoot/../../suite-runner.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Cases.Count -ne 29 -or $suite.Cases[17].Id -cne 'zero-positive-descriptor') {
    throw "Incomplete launch-trial-closure inventory or missing gameplay boundary in $PSScriptRoot/suite.psd1"
}
$previousModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    if (!$LegacyOutput) {
        Invoke-RegisteredSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs
        return
    }

    # The original Xmake command includes the seven separately registered gameplay
    # suites between the baseline and descriptor cases. A focused case never runs them.
    $runRoot = New-VerificationRun -Area testing
    foreach ($entry in $suite.Cases) {
        if ($entry.Id -ceq 'zero-positive-descriptor') {
            $controls = "$PSScriptRoot/../../../live/gameplay/tests/controls.ps1"
            $scratch = (New-Item -Path $runRoot -Name 'gameplay' -ItemType Directory).FullName
            try {
                & $controls -Scratch $scratch
                if (!$?) { throw 'Gameplay controls exited unsuccessfully.' }
            }
            catch { throw "launch-trial-closure/gameplay [$controls] $($_.Exception.Message)" }
        }
        try {
            $directory = (New-Item -Path $runRoot -Name $entry.Id -ItemType Directory).FullName
            & $entry.File -Inputs @{} -CaseRoot $directory
            if (!$?) { throw 'Closure case exited unsuccessfully.' }
        } catch {
            throw "launch-trial-closure/$($entry.Id) [$($entry.File)] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
        }
    }
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process')
}
