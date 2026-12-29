#Requires -Version 7.2
# Keep the ordered legacy rows used by test-live-fixtures.
$ErrorActionPreference = 'Stop'
$result = $null
& "$PSScriptRoot/../suites/launch-graph/run.ps1" -LegacyRows | ForEach-Object {
    if ($_ -is [string]) { $_ }
    elseif ($null -eq $result) { $result = $_ }
    else { throw 'Unexpected additional launch-graph verdict.' }
}
if ($result.Suite -cne 'launch-graph' -or $result.Scope -cne 'suite' -or $result.Result -cne 'pass' -or
    $result.Cases.Count -ne 14 -or @($result.Cases | Where-Object { $_.Result -cne 'pass' }).Count) {
    throw 'Incomplete launch-graph result from suites/launch-graph/run.ps1'
}
