param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows
Reset-ReadinessClock @(5239,5240)
Assert-ReadinessRefusal 'expired during complete read' 'unavailable before the original wake' 0
