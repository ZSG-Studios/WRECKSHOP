param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces[1].rows[0].tick = 6
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Confirmed tick mismatch')) {
    throw "Expected Confirmed tick mismatch, observed '$message'"
}
'wrong-tick'
