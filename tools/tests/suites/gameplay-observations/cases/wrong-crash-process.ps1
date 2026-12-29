param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces[3].rows[0].process = 'client-b'
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Observation row provenance mismatch')) {
    throw "Expected Observation row provenance mismatch, observed '$message'"
}
'wrong-crash-process'
