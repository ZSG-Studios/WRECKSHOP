param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-unknown-cause';reason='authoritative B:2 timeout';change={param($row) $row.reason='unknown'}}
'full-timeout-unknown-cause'
