param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-control-receipt-scope';reason='Bound native control receipt differs';change={param($f) $f.Launcher.controls[1].scope='nativeHostOperation'}}
'native-control-receipt-scope'
