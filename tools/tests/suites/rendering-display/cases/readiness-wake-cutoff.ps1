param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..4]
Reset-ReadinessClock @(4755,4756,5240) -OnWait { Write-ReadinessRows $f $f.Rows }
Assert-ReadinessRefusal 'ready only at first wake' 'unavailable before the original wake' 1
