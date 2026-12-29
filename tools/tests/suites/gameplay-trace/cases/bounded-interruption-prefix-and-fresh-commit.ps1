param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$inputSet = New-TraceFixture -Interrupt
$result = ConvertFrom-LiveTrace @inputSet
if ($result.worker.Count -ne 1 -or $result.worker[0].incarnation -ne 3 -or
    $result.interruptedWorker.status -cne 'incomplete-prefix-only' -or $result.interruptedWorker.terminalRecordPresent -or
    $result.interruptedWorker.committedPrefix.Count -ne 1 -or
    $result.interruptedWorker.committedPrefix[0].requestId -cne '17' -or $result.interruptedWorker.restart.requestId -cne '19' -or
    $result.interruptedWorker.qualificationSequence -ne $inputSet.Launcher.workerInterruption.qualificationSequence -or
    $result.clientViews.Count -ne 4) {
    throw 'Fixture failed: bounded-interruption-prefix-and-fresh-commit'
}
'bounded-interruption-prefix-and-fresh-commit'
