param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$inputSet = New-ObservationFixture
$capture = Join-LiveObservation @inputSet
if ($capture.authority.Count -ne 3 -or $capture.recipients.Count -ne 6 -or $capture.worker.Count -ne 2 -or
    $capture.authority[0].runId -cne 'run-1' -or $capture.authority[0].sessionId -cne 'session-1' -or
    $capture.authority[0].process -cne 'host' -or $capture.recipients[3].process -cne 'client-b' -or
    $capture.recipients[4].process -cne 'client-clean' -or $capture.recipients[4].epoch -ne 2 -or
    $capture.recipients[5].process -cne 'client-c' -or $capture.recipients[5].epoch -ne 3 -or
    $capture.recipients[3].runId -cne 'run-1' -or $capture.recipients[3].sessionId -cne 'session-1' -or
    $capture.recipients[0].cueIds[0] -cne 'begin-1' -or $capture.recipients[3].cueIds.Count -ne 0 -or
    $capture.worker[1].process -cne 'worker-2' -or $capture.worker[1].requestTick -ne 7 -or
    $capture.worker[0].Contains('localLabel') -or $capture.droppedRecords -ne 0) {
    throw 'Positive fixture failed: matched-process-attempts'
}
'matched-process-attempts'
