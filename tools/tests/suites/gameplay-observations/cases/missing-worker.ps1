param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.WorkerTraces = @($inputSet.WorkerTraces[0])
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Missing declared worker trace')) {
    throw "Expected Missing declared worker trace, observed '$message'"
}
'missing-worker'
