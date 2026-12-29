#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$prior = Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
$priorValue = $prior.Value
try {
    Assert-DispatchFailure -CaseRoot $CaseRoot -Body 'exit 7' -Message 'Case script failed.'
} finally {
    if ($prior) { $global:LASTEXITCODE = $priorValue }
    else { Remove-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue }
}
