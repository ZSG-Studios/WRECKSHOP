param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-validator-recipient-change';reason='Recipient disagrees';change={param($f) $f.Clients.A.snapshots['8'].contacts=3}}
'native-validator-recipient-change'
