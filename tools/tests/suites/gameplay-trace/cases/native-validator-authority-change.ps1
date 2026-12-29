param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-validator-authority-change';reason='Authority changed';change={param($f) $f.Lane['7'].snapshot.revision=5}}
'native-validator-authority-change'
