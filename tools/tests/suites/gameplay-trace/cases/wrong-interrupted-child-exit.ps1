param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='wrong-interrupted-child-exit';reason='loss or replacement lifecycle differs from sidecar'; interrupted=$true; change={
        param($f) $f.Launcher.workers[0].exit=8
    }}
'wrong-interrupted-child-exit'
