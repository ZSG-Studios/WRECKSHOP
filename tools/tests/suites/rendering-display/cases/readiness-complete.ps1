param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows
Reset-ReadinessClock @(4755,4756)
Assert-OriginalBinding (Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700)
if ($waits) { throw 'Already available evidence waited' }
'PASS existing complete evidence'
