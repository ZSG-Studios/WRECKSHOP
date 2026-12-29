param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$inputSet.WorkerTraces[0].droppedRecords = 1
$message = $null
try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
if (!$message -or !$message.Contains('dropped records')) {
    throw "Expected dropped records, observed '$message'"
}
'dropped'
