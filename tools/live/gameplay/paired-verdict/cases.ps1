#Requires -Version 7.2
param([Parameter(Mandatory)][string]$Scratch, [string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
$Inputs = $Inputs.Clone()
$Inputs.Scratch = $Scratch
$selection = @{ Inputs = $Inputs }
if ($PSBoundParameters.ContainsKey('CaseId')) { $selection.CaseId = $CaseId }
$result = & "$PSScriptRoot/../../../tests/suites/gameplay-trial-sources/run.ps1" @selection

# Only the original substitution and worker cases wrote success diagnostics.
foreach ($row in $result.Cases) {
    if ($row.Value -is [string]) { $row.Value }
}
