param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
$withoutAdmission = $f.Rows[5].Clone(); $withoutAdmission.sequence = 4
Write-ReadinessRows $f ($f.Rows[0..3] + $withoutAdmission)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'publication contradicts missing timed admission' 'B D29 timed admission' 0
