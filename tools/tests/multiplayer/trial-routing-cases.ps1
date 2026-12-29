#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$result = $null
& "$PSScriptRoot/../suites/launch-trial-routing/run.ps1" -LegacyRows | ForEach-Object {
    if ($_ -is [string]) { $_ }
    elseif ($null -eq $result) { $result = $_ }
    else { throw 'Unexpected additional launch-trial-routing verdict.' }
}
if ($result.Suite -cne 'launch-trial-routing' -or $result.Scope -cne 'suite' -or
    $result.Result -cne 'pass' -or $result.Cases.Count -ne 14) {
    throw 'Incomplete launch-trial-routing result from suites/launch-trial-routing/run.ps1'
}
