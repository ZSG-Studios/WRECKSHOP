#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../build-selection.ps1"
$progress = Get-BuildProgress $PSScriptRoot $CaseId
$cases = @(& "$PSScriptRoot/dispatch.ps1" @PSBoundParameters | ForEach-Object {
    if ($progress) { $progress.Observed.Add($_.Id) }
    Write-Host "[build-validation-lifecycle/$($_.Id)] $($_.Message) [$($_.File)]"
    [pscustomobject]@{ Id = $_.Id; File = $_.File; Result = $_.Result }
})
[pscustomobject]@{
    Suite = 'build-validation-lifecycle'
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = $cases
}
