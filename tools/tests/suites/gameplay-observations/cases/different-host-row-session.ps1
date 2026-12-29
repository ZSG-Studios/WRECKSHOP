param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.HostTrace.rows[0].sessionId = 'session-2'
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Observation row provenance mismatch')) {
    throw "Expected Observation row provenance mismatch, observed '$message'"
}
'different-host-row-session'
