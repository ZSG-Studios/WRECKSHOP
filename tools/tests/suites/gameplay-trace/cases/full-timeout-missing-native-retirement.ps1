param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-missing-native-retirement';reason='authoritative B:2 timeout';change={param($row,$fresh,$rows) $rows.Remove($row)}}
'full-timeout-missing-native-retirement'
