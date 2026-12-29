param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-short-idle';reason='authoritative B:2 timeout';change={param($row) $row.idleMilliseconds=9999}}
'full-timeout-short-idle'
