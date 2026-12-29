#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

$result = & (Join-Path $PSScriptRoot 'suites/build-run-history/run.ps1')
if ($result.Scope -cne 'suite' -or $result.Result -cne 'pass') { throw 'Incomplete build-run-history suite.' }
Write-Output 'PASS run IDs, Keep 2, default Keep 5, new and unlisted subjects, lists apart from runs, stale and concurrent claims, and preservation of incomplete, malformed and unrelated runs.'
