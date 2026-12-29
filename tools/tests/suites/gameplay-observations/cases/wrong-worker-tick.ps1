param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.WorkerTraces[1].rows[0].requestTick = 8
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('mismatched worker correlation')) {
    throw "Expected mismatched worker correlation, observed '$message'"
}
'wrong-worker-tick'
