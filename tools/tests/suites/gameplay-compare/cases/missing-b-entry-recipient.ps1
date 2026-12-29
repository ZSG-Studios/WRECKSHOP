param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ComparisonRefused @{ Id='missing'; Error='Missing recipient b-entry/B:1'; Change={
        param($t) $t.recipients = @($t.recipients | Where-Object { $_.sample -cne 'b-entry' -or $_.recipient -cne 'B' }) } }
'missing'
