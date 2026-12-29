param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$inputSet = New-TraceFixture -Interrupt
$inputSet.Remove('InterruptionReceipt')
$inputSet.Plan.Steps = @(
    @{Action='Control';Control='worker-interrupted';BeforeTick=3}
    @{Action='Control';Control='fresh-worker-control';BeforeTick=4}
)
$digest = 'B' * 64
$inputSet.Launcher.controls = @(
    @{name='worker-interrupted';scope='armedOwnedWorkerLoss';role='Host';attempt=1;process=101;serverPid=201
        requestOrdinal=1;tick=2;notBeforeTick=2;beforeTick=3;workerIncarnation=1;nativeEvidenceId='host-control-201-1-2'
        receiptPath='connection-evidence/control-1.json';receiptSha256=$digest;evidenceId="connection-evidence/control-1.json@$digest"}
    @{name='fresh-worker-control';scope='recoveryReady';role='Host';attempt=1;process=101;serverPid=201
        requestOrdinal=2;tick=3;notBeforeTick=3;beforeTick=4;workerIncarnation=3;nativeEvidenceId='host-control-201-2-3'
        receiptPath='connection-evidence/control-2.json';receiptSha256=$digest;evidenceId="connection-evidence/control-2.json@$digest"}
)
$inputSet.Launcher.workerInterruption.controlTick = 2
$inputSet.Launcher.workerInterruption.evidenceId = $inputSet.Launcher.controls[0].evidenceId
$result = ConvertFrom-LiveTrace @inputSet
if ($result.interruptedWorker.terminalRecordPresent -or $result.interruptedWorker.restart.requestId -cne '19' -or
    $result.nativeControls.Count -ne 2 -or $result.nativeControls[0].scope -cne 'armedOwnedWorkerLoss') {
    throw 'Fixture failed: launcher-and-sidecar-without-legacy-receipt'
}
'launcher-and-sidecar-without-legacy-receipt'
