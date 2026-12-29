param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-validator-arming-only';reason='Missing actual host validator fixture outcome';change={param($f) $f.Lines=@()}}
'native-validator-arming-only'
