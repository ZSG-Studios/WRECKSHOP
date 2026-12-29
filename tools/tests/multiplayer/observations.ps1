#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/observations.ps1"

function New-Snapshot($Sample, $Tick, $X, $Owner, $Revision, $Contacts, [string[]] $Cues = @()) {
    @{
        sample=$Sample; tick=$Tick; bodyId='lane'; positionMm=@($X,0,0)
        owner=$Owner; revision=$Revision; contacts=$Contacts; cueIds=$Cues
    }
}

function New-Recipient($Snapshot, $Recipient, $Epoch, $Process) {
    $Snapshot.recipient = $Recipient
    $Snapshot.epoch = $Epoch
    $Snapshot.process = $Process
    $Snapshot
}

function New-Trace($Process, [object[]] $Rows) {
    @{ schemaVersion=1; runId='run-1'; sessionId='session-1'; process=$Process; droppedRecords=0; rows=$Rows }
}

function New-ObservationFixture {
    $hostTrace = New-Trace 'host' @(
        (New-Snapshot 'joined' 5 10 'A' 1 1 @('begin-1'))
        (New-Snapshot 'clean-return' 6 10 'A' 1 1)
        (New-Snapshot 'returned' 8 20 'A' 2 1)
    )
    $hostTrace.workerLinks = @(
        @{ sample='joined'; tick=5; requestId='request-1'; requestTick=4; incarnation=1 }
        @{ sample='returned'; tick=8; requestId='request-2'; requestTick=7; incarnation=2 }
    )
    $a = New-Trace 'client-a' @(
        (New-Recipient (New-Snapshot 'joined' 5 10 'A' 1 1 @('begin-1')) 'A' 1 'client-a')
        (New-Recipient (New-Snapshot 'clean-return' 6 10 'A' 1 1) 'A' 1 'client-a')
        (New-Recipient (New-Snapshot 'returned' 8 20 'A' 2 1) 'A' 1 'client-a')
    )
    $a.role = 'A'
    $b = New-Trace 'client-b' @(
        (New-Recipient (New-Snapshot 'joined' 5 10 'A' 1 1) 'B' 1 'client-b')
    )
    $b.role = 'B'
    $clean = New-Trace 'client-clean' @(
        (New-Recipient (New-Snapshot 'clean-return' 6 10 'A' 1 1) 'B' 2 'client-clean')
    )
    $clean.role = 'BClean'
    $crash = New-Trace 'client-c' @(
        (New-Recipient (New-Snapshot 'returned' 8 20 'A' 2 1) 'B' 3 'client-c')
    )
    $crash.role = 'BCrash'
    $worker1 = New-Trace 'worker-1' @(@{ requestId='request-1'; requestTick=4; outcome='reply'; localLabel='omit-me' })
    $worker1.incarnation = 1
    $worker2 = New-Trace 'worker-2' @(@{ requestId='request-2'; requestTick=7; outcome='reply' })
    $worker2.incarnation = 2
    @{
        Manifest = @{
            schemaVersion=1; scope='windows-live'; runId='run-1'; sessionId='session-1'; bodyId='lane'
            processes=@{ authority='host'; A='client-a'; B='client-b'; BClean='client-clean'; BCrash='client-c' }
            workers=@{ '1'='worker-1'; '2'='worker-2' }
        }
        Expected = @{
            SchemaVersion=1; Scope='windows-live'
            Samples=@(
                @{ Id='joined'; To=@('A:1','B:1') }
                @{ Id='clean-return'; To=@('A:1','B:2') }
                @{ Id='returned'; To=@('A:1','B:3') }
            )
        }
        HostTrace=$hostTrace; ClientTraces=@($a,$b,$clean,$crash); WorkerTraces=@($worker1,$worker2)
    }
}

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

# A validly shaped disagreement must be preserved for the independent comparator.
$inputSet = New-ObservationFixture
$inputSet.ClientTraces[1].rows[0].positionMm[0] = -7
$capture = Join-LiveObservation @inputSet
if ($capture.recipients[3].positionMm[0] -ne -7 -or $capture.authority[0].positionMm[0] -ne 10) {
    throw 'Positive fixture failed: preserve-recipient-disagreement'
}

$cases = @(
    @{ Name='missing-recipient'; Change={ param($f) $f.ClientTraces[1].rows = @() }; Error='Missing frozen recipient samples' }
    @{ Name='duplicate-recipient'; Change={ param($f) $f.ClientTraces[0].rows += $f.ClientTraces[0].rows[0] }; Error='Unexpected or duplicate recipient sample' }
    @{ Name='wrong-tick'; Change={ param($f) $f.ClientTraces[1].rows[0].tick = 6 }; Error='Confirmed tick mismatch' }
    @{ Name='missing-cues'; Change={ param($f) $f.ClientTraces[1].rows[0].Remove('cueIds') }; Error='missing cueIds' }
    @{ Name='dropped'; Change={ param($f) $f.WorkerTraces[0].droppedRecords = 1 }; Error='dropped records' }
    @{ Name='different-run'; Change={ param($f) $f.ClientTraces[0].runId = 'run-2' }; Error='mismatched client trace' }
    @{ Name='wrong-worker-tick'; Change={ param($f) $f.WorkerTraces[1].rows[0].requestTick = 8 }; Error='mismatched worker correlation' }
    @{ Name='missing-worker'; Change={ param($f) $f.WorkerTraces = @($f.WorkerTraces[0]) }; Error='Missing declared worker trace' }
    @{ Name='wrong-crash-process'; Change={ param($f) $f.ClientTraces[3].rows[0].process = 'client-b' }; Error='Observation row provenance mismatch' }
    @{ Name='wrong-clean-process'; Change={ param($f) $f.ClientTraces[2].rows[0].process = 'client-b' }; Error='Observation row provenance mismatch' }
    @{ Name='wrong-clean-epoch'; Change={ param($f) $f.ClientTraces[2].rows[0].epoch = 1 }; Error='Unexpected or duplicate recipient sample' }
    @{ Name='reused-clean-process'; Change={ param($f) $f.Manifest.processes.BClean = 'client-b' }; Error='Duplicate manifest process identity' }
    @{ Name='missing-clean-trace'; Change={ param($f) $f.ClientTraces = @($f.ClientTraces[0],$f.ClientTraces[1],$f.ClientTraces[3]) }; Error='Missing frozen recipient samples' }
    @{ Name='different-host-row-session'; Change={ param($f) $f.HostTrace.rows[0].sessionId = 'session-2' }; Error='Observation row provenance mismatch' }
)
foreach ($case in $cases) {
    $inputSet = New-ObservationFixture
    $null = & $case.Change $inputSet
    $message = $null
    try { $null = Join-LiveObservation @inputSet } catch { $message = $_.Exception.Message }
    if (!$message -or !$message.Contains($case.Error)) { throw "Observation negative fixture failed: $($case.Name)" }
}
[pscustomobject]@{
    Result = 'pass'
    Positive = @('matched-process-attempts','preserve-recipient-disagreement')
    Negative = @($cases.Name)
}

& "$PSScriptRoot/full-display-readiness.ps1"
& "$PSScriptRoot/full-plan-cases.ps1"
& "$PSScriptRoot/d29-projection-cases.ps1"
