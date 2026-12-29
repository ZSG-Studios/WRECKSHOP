#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$result = & "$PSScriptRoot/../suites/launch-preflight/run.ps1"
if ($result -isnot [pscustomobject] -or $result.Suite -cne 'launch-preflight' -or
    $result.Scope -cne 'suite' -or $result.Result -cne 'pass' -or
    $result.Cases.Count -ne 33 -or $result.Blocked -ne 27 -or
    @($result.Cases | Where-Object { $_.Result -cne 'pass' }).Count) {
    throw 'Incomplete launch-preflight result from suites/launch-preflight/run.ps1'
}
"Process preflight PASS $($result.Cases.Count) synthetic decisions, $($result.Blocked) blocked, $($result.Cases.Count-$result.Blocked) clear for further checks, zero workload calls."
