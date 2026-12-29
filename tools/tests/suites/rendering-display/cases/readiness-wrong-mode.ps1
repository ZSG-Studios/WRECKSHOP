param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows
$f.Context.mode = 'GameplayZero'
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'selected route cannot use Full binding' 'out of phase' 0
