#Requires -Version 7.2
# Preserve the single summary row consumed by the offline fixture runner.
$ErrorActionPreference = 'Stop'
$result = & "$PSScriptRoot/../suites/launch-pins/run.ps1"
if ($result.Suite -cne 'launch-pins' -or $result.Scope -cne 'suite' -or $result.Result -cne 'pass' -or
    $result.Cases.Count -ne 19 -or @($result.Cases | Where-Object { $_.Result -cne 'pass' }).Count -or
    [string]::IsNullOrWhiteSpace($result.RunDirectory)) {
    throw 'Incomplete launch-pins result from suites/launch-pins/run.ps1'
}
"Live pin fixture cases passed: $($result.RunDirectory)"

