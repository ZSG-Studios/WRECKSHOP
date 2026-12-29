#Requires -Version 7.2
param([string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
$selection = @{ Inputs = $Inputs }
if ($PSBoundParameters.ContainsKey('CaseId')) { $selection.CaseId = $CaseId }
$result = & "$PSScriptRoot/../../../tests/suites/gameplay-trial-retained/run.ps1" @selection

if ($CaseId) { $result.Cases[0].Value; return }
foreach ($leg in 'zero','impaired') {
    $rows = @($result.Cases | Where-Object Id -CLike "$leg-*")
    if ($rows.Count -ne 13 -or $rows[0].Value -cne "$leg retained finish matched") {
        throw "Incomplete $leg retained finish inventory"
    }
    $rows[0].Value
    "$leg $($rows.Count - 1) retained finish refusals"
}
