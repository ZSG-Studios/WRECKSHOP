#Requires -Version 7.2
param([string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
$selection = @{ Inputs = $Inputs }
if ($PSBoundParameters.ContainsKey('CaseId')) { $selection.CaseId = $CaseId }
$result = & "$PSScriptRoot/../../../tests/suites/gameplay-trial-baselines/run.ps1" @selection

if ($CaseId) { $result.Cases[0].Value; return }
foreach ($leg in 'zero','impaired') {
    $rows = @($result.Cases | Where-Object Id -CLike "$leg-*")
    $T = if ($leg -ceq 'zero') { 1000 } else { 2000 }
    if ($rows.Count -ne 24 -or $rows[0].Value -ne $T) { throw "Incomplete $leg baseline inventory" }
    "Baseline T=$T original pair and $($rows.Count - 1) exact refusals passed"
}
