param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
$f.Rows[5].peer = 99
Write-ReadinessRows $f $f.Rows
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'contradictory complete B publication' 'B D29 baseline publication' 0
