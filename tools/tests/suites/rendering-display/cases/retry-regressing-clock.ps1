param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..4]
Reset-ReadinessClock @(4755,4757,4756,4758) -OnWait { Write-ReadinessRows $f $f.Rows }
Assert-ReadinessRefusal 'authority tick regressed between reads' 'unavailable before the original wake' 1
