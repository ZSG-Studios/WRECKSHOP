param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.ClientTraces[0].rows += $inputSet.ClientTraces[0].rows[0]
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('Unexpected or duplicate recipient sample')) {
    throw "Expected Unexpected or duplicate recipient sample, observed '$message'"
}
'duplicate-recipient'
