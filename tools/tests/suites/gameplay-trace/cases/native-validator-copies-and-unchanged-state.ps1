param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$native = New-NativeControlFixture
$join = @(Join-LiveNativeControlObservation @native)
if ($join.Count -ne 4 -or $join[0].observations.Count -ne 0 -or $join[1].observations[0].inputSequence -ne 28 -or
    $join[2].observations[0].workerExchangeSequence -ne 30 -or $join[3].observations[0].requestId -ne 19 -or
    $native.HostWorker['3/19'].outcome -cne 'reply') {
    throw 'Native validator fixture receipts lost actual observations or changed the wire outcome'
}
'native-validator-copies-and-unchanged-state'
