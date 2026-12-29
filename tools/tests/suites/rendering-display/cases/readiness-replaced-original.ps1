param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows
$f.Context.active.B = @{record=$f.Context.active.B.record.Clone()}
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'replaced original record' 'original changed' 0
