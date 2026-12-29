#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
if ($args.Count) { throw 'Contact denial fixture does not accept arguments' }

foreach ($group in 'denial','encounter','presenter','lifecycle') {
    & "$PSScriptRoot/../suites/gameplay-contact-$group/run.ps1" -LegacyRows
}
