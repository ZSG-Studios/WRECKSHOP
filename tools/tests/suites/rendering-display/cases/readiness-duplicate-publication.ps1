param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
$duplicate = $f.Rows[5].Clone(); $duplicate.sequence = 6
Write-ReadinessRows $f ($f.Rows + $duplicate)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'duplicate complete B publication' 'B D29 baseline publication' 0
