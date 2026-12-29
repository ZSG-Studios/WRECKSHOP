#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$result = & "$PSScriptRoot/../suites/rendering-performance/run.ps1"
if ($result.Suite -cne 'rendering-performance' -or $result.Scope -cne 'suite' -or
    $result.Result -cne 'pass' -or $result.Cases.Count -ne 18) {
    throw 'Expected all 18 rendering-performance cases.'
}
"Performance fixture: $($result.Cases.Count)/18 cases passed."
& "$PSScriptRoot/h11-functional-cases.ps1"
