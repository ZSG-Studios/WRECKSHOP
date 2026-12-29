param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-missing-idle';reason='authoritative B:2 timeout';change={param($row) $row.Remove('idleMilliseconds')}}
'full-timeout-missing-idle'
