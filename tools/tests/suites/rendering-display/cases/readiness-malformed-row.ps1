param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..4]
[IO.File]::AppendAllText($f.HostPath,'{"kind":' + [char]10)
Reset-ReadinessClock @(4755)
Assert-ReadinessRefusal 'malformed complete row' 'JSON' 0
