param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces[0].runId = 'run-2'
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('mismatched client trace')) {
    throw "Expected mismatched client trace, observed '$message'"
}
'different-run'
