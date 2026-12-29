param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-unknown-kind';reason='Unknown authority observation kind';change={param($row) $row.kind='unknownRetirement'}}
'full-timeout-unknown-kind'
