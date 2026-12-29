param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeRefusal @{id='native-control-receipt-host';reason='Bound native control receipt differs';change={param($f) $f.Launcher.controls[1].serverPid=202}}
'native-control-receipt-host'
