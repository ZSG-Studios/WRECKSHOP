#Requires -Version 7.2
# The layout launcher consumes the original PASS/FAIL rows on its output stream.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/suites/discovery/run.ps1" -LegacyRows
