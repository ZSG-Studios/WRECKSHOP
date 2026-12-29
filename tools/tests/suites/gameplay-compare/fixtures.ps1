$gameplayFixtures = [IO.Path]::GetFullPath("$PSScriptRoot/../../multiplayer")
$ErrorActionPreference = 'Stop'
. "$gameplayFixtures/compare.ps1"

# Independently authored: sample, X mm, owner, contacts, new cue, recipients.
$fixture = @'
a-baseline -100 none 0 - A:1
a-entry 10 A 1 first A:1
a-held-inside 10 A 1 - A:1
a-exit 100 A 1 - A:1
b-first-join 100 A 1 - A:1,B:1
b-entry -10 B 2 second A:1,B:1
b-exit -100 B 2 - A:1,B:1
contention-a -110 A 2 - A:1,B:1
contention-b -90 B 2 - A:1,B:1
repeated-input -90 B 2 - A:1,B:1
addon-disabled -90 B 2 - A:1,B:1
movement-denied -90 B 2 - A:1,B:1
position-hidden -80 B 2 - A:1,B:1
contact-hidden -60 B 3 third A:1,B:1
grants-restored 100 B 3 - A:1,B:1
expired-generation 100 B 3 - A:1,B:1
bad-second-command 100 B 3 - A:1,B:1
bad-worker-reply 100 B 3 - A:1,B:1
worker-interrupted 100 B 3 - A:1,B:1
fresh-worker-control 110 B 3 - A:1,B:1
b-clean-away 120 A 3 - A:1
b-clean-rejoin 120 A 3 - A:1,B:2
b-holds-before-crash 130 B 3 - A:1,B:2
b-crash-away 140 A 3 - A:1
b-crash-rejoin 140 A 3 - A:1,B:3
'@

function New-LiveTrace {
    $trace = @{
        schemaVersion = 1; scope = 'windows-live'; runId = 'example-run'
        sessionId = 'example-session'; bodyId = 'lane-body'; droppedRecords = 0
        processes = @{ authority = 'p-host'; A = 'p-a'; B = 'p-b'; BClean = 'p-b-clean'; BCrash = 'p-b-fresh' }
    }
    $authority = [Collections.Generic.List[object]]::new()
    $recipients = [Collections.Generic.List[object]]::new()
    $tick = 30
    $revision = 9
    foreach ($line in ($fixture -split '\r?\n')) {
        $sample,$x,$owner,$contacts,$cue,$targets = $line.Split(' ')
        if ($authority.Count -and $authority[-1].positionMm[0] -ne [int]$x) { $revision++ }
        $hostRow = @{
            sample = $sample; tick = $tick++; bodyId = $trace.bodyId; runId = $trace.runId
            sessionId = $trace.sessionId; process = $trace.processes.authority
            positionMm = @([int]$x,0,0); owner = $owner; revision = $revision
            contacts = [int]$contacts; cueIds = @(if ($cue -cne '-') { $cue })
        }
        $authority.Add($hostRow)
        foreach ($wanted in $targets.Split(',')) {
            $role,$epoch = $wanted.Split(':')
            $row = $hostRow.Clone()
            $row.recipient = $role
            $row.epoch = [int]$epoch
            $row.process = switch ($wanted) {
                'B:2' { 'p-b-clean' }
                'B:3' { 'p-b-fresh' }
                default { $trace.processes[$role] }
            }
            if ($wanted -ceq 'B:1' -and $sample -ceq 'position-hidden') { $row.positionMm = @(0,0,0) }
            if ($wanted -ceq 'B:1' -and $sample -ceq 'contact-hidden') {
                $row.contacts = 0
                $row.cueIds = @()
            }
            $recipients.Add($row)
        }
    }
    $trace.authority = $authority.ToArray()
    $trace.recipients = $recipients.ToArray()
    $trace
}

function Get-BObservation($Trace, [string]$Sample) {
    $Trace.recipients | Where-Object { $_.sample -ceq $Sample -and $_.recipient -ceq 'B' }
}

function Assert-ComparisonRefused($case) {
    $trace = New-LiveTrace
    & $case.Change $trace
    $message = $null
    try { $null = Compare-LiveObservation $trace } catch { $message = $_.Exception.Message }
    if ($message -cne $case.Error) { throw "$($case.Id): expected '$($case.Error)', observed '$message'" }
}
