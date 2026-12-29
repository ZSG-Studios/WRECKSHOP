#Requires -Version 7.2
param([string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
$selection = @{ Inputs = $Inputs }
if ($PSBoundParameters.ContainsKey('CaseId')) { $selection.CaseId = $CaseId }
$result = & "$PSScriptRoot/../../../tests/suites/gameplay-trial-occurrences/run.ps1" @selection
$result.Cases | ForEach-Object { $_.Value }
