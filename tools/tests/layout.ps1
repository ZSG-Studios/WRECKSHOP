#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

# The legacy launcher counts only discovery rows in its shared validation log.
$results = @(& "$PSScriptRoot/suites/layout/run.ps1")
if ($results.Count -ne 1 -or $results[0].Suite -cne 'layout' -or
    $results[0].Scope -cne 'suite' -or $results[0].Result -cne 'pass') {
    throw 'The layout suite did not return a complete passing result.'
}
$inventory = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/expected.psd1"
$packageCount = @($inventory.Packages | Where-Object State -eq 'current').Count
Write-Output "Layout verified for the platform, SDK, movement experience and $packageCount addon fixtures."
