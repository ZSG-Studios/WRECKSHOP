param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..4]
Reset-ReadinessClock @(4755,4756,4757) -OnWait {
    $f.Rows[3].state.bodyId = 18
    Write-ReadinessRows $f $f.Rows
}
Assert-ReadinessRefusal 'changed original A during B retry' 'D29 baseline body' 1
