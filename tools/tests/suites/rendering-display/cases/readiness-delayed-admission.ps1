param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..3]
Reset-ReadinessClock @(4755,4756,4757,4758) -OnWait { Write-ReadinessRows $f $f.Rows }
Assert-OriginalBinding (Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700)
if ($waits -ne 1) { throw 'Expected one bounded retry for the same B tail' }
'PASS delayed timed admission and original B publication'
