param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-validator-duplicate';reason='Duplicate or out-of-window';change={param($f) $f.Lines+=@($f.Lines[2])}}
'native-validator-duplicate'
