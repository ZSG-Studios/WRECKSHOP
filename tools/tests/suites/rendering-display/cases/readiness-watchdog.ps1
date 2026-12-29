param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..4]
Reset-ReadinessClock @(4755,4756) -Limit 2
Assert-ReadinessRefusal 'never ready by existing watchdog' 'Session deadline expired' 1
