param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-TraceRefusal @{id='missing-launcher-interruption-receipt';reason='launcher worker interruption receipt'; interrupted=$true; change={
        param($f) $f.Launcher.Remove('workerInterruption')
    }}
'missing-launcher-interruption-receipt'
