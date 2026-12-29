#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../live/observations.ps1"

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
