#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs) { throw 'build-notices requires a hashtable of inputs.' }
foreach ($key in $Inputs.psbase.Keys) {
    if ($key -cnotin 'Data','CargoHome' -or $Inputs[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($Inputs[$key])) {
        throw 'build-notices accepts only Data and CargoHome path strings.'
    }
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    throw 'build-notices requires a primary Windows x64 workspace.'
}
$parameters = $Inputs.Clone()
if ($PSBoundParameters.ContainsKey('CaseId')) { $parameters.CaseId = $CaseId }
$callerModules = [Environment]::GetEnvironmentVariable('PSModulePath','Process')
try {
    # Only the registered coordinator allocates evidence. Direct -Check remains read-only.
    . "$PSScriptRoot/../build-selection.ps1"
    $noticeProgress = Get-BuildProgress $PSScriptRoot $CaseId
    if ($noticeProgress) {
        . "$PSScriptRoot/../../suite-runner.ps1"
        $noticeRoot = New-VerificationRun -Area testing
        $noticeProgress.Scratch = [IO.Path]::GetFileName($noticeRoot)
    }
    & "$PSScriptRoot/../../../notices.ps1" -Check -PassThru @parameters
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($callerModules ?? [NullString]::Value), 'Process')
}
