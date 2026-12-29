param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../readiness.ps1"
Write-ReadinessRows $f $f.Rows[0..4]
$row = ConvertTo-Json $f.Rows[5] -Compress -Depth 8
$partial = 19
[IO.File]::AppendAllText($f.HostPath,$row.Substring(0,$partial))
Reset-ReadinessClock @(4755,4756,4757,4758) -OnWait {
    [IO.File]::AppendAllText($f.HostPath,$row.Substring($partial) + [char]10)
}
Assert-OriginalBinding (Wait-LiveFullDisplayBinding $f.Context $plan 1300 2700)
if ($waits -ne 1) { throw 'Expected one bounded retry' }
'PASS delayed original publication completed across two writes'
