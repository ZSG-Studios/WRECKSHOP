param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
$duplicate = $f.Rows[5].Clone(); $duplicate.sequence = 6
$duplicate.peer = 99
Write-ReadinessRows $f ($f.Rows + $duplicate)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'matching and contradictory B publications' 'Contradictory Full display' 0
