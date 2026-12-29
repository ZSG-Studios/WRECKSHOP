#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'suite.psd1'
$selector = 'native-world'
if ($PSBoundParameters.ContainsKey('CaseId')) { $selector += "/$CaseId" }
. "$PSScriptRoot/../../suite-registry.ps1"
$registered = Read-RegisteredSuite $PSScriptRoot
$worldSelection = Resolve-SuiteSelection -Suites @($registered) -Selectors @($selector)
foreach ($key in $Inputs.psbase.Keys) {
    if ($key -isnot [string] -or $key -cnotin 'Offline','KeepRuns','RunLabel') {
        throw "$selector [$source] unknown input '$key'."
    }
}
# Use the standard Windows source identity, toolchain, run claim, receipt and
# retention lifecycle. Pass selection in this invocation only, never via env.
$nativeWorldSuiteRequest = @{ CaseId = $worldSelection.CaseId; Result = $null }
$savedModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    . "$PSScriptRoot/../../../wreckshop.ps1" -Command world @Inputs | Out-Host
    . "$PSScriptRoot/../native-evidence.ps1"
    Save-NativeSuiteEvidence $worldSelection $nativeWorldSuiteRequest.Result
    $nativeWorldSuiteRequest.Result
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
catch { throw "$selector [$source] $($_.Exception.Message)" }
finally { [Environment]::SetEnvironmentVariable('PSModulePath', $savedModulePath, 'Process') }
