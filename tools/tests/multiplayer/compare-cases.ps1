#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/compare.ps1"

# Independently authored: sample, X mm, owner, contacts, new cue, recipients.
$fixture = @'
a-baseline 0 none 0 - A:1
a-entry 10 A 1 first A:1
a-held-inside 10 A 1 - A:1
a-exit 20 A 1 - A:1
b-first-join 20 A 1 - A:1,B:1
b-entry 10 B 2 second A:1,B:1
b-exit 0 B 2 - A:1,B:1
contention-a 1 A 2 - A:1,B:1
contention-b 2 B 2 - A:1,B:1
repeated-input 2 B 2 - A:1,B:1
addon-disabled 2 B 2 - A:1,B:1
movement-denied 2 B 2 - A:1,B:1
position-hidden 3 B 2 - A:1,B:1
contact-hidden 10 B 3 third A:1,B:1
grants-restored 11 B 3 - A:1,B:1
expired-generation 11 B 3 - A:1,B:1
bad-second-command 11 B 3 - A:1,B:1
bad-worker-reply 11 B 3 - A:1,B:1
worker-interrupted 11 B 3 - A:1,B:1
fresh-worker-control 12 B 3 - A:1,B:1
b-clean-away 13 A 3 - A:1
b-clean-rejoin 13 A 3 - A:1,B:2
b-holds-before-crash 14 B 3 - A:1,B:2
b-crash-away 15 A 3 - A:1
b-crash-rejoin 15 A 3 - A:1,B:3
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
    foreach ($line in ($fixture -split '\r?\n')) {
        $sample,$x,$owner,$contacts,$cue,$targets = $line.Split(' ')
        $hostRow = @{
            sample = $sample; tick = $tick++; bodyId = $trace.bodyId; runId = $trace.runId
            sessionId = $trace.sessionId; process = $trace.processes.authority
            positionMm = @([int]$x,0,0); owner = $owner; revision = 9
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

$positive = Compare-LiveObservation (New-LiveTrace)
if ($positive.Result -cne 'pass' -or $positive.AuthoritySamples -ne 25 -or $positive.RecipientSamples -ne 44) {
    throw 'Positive trace did not pass with the expected sample counts'
}
'PASS positive'

$cases = @(
    @{ Id='missing'; Error='Missing recipient b-entry/B:1'; Change={
        param($t) $t.recipients = @($t.recipients | Where-Object { $_.sample -cne 'b-entry' -or $_.recipient -cne 'B' }) } }
    @{ Id='duplicate'; Error='Duplicate recipient a-baseline/A:1'; Change={
        param($t) $t.recipients += $t.recipients[0] } }
    @{ Id='wrong-tick'; Error='b-entry/B:1 confirmed tick or process mismatch'; Change={
        param($t) (Get-BObservation $t b-entry).tick-- } }
    @{ Id='cross-session'; Error='b-entry/B:1 recipient provenance mismatch'; Change={
        param($t) (Get-BObservation $t b-entry).sessionId = 'other-session' } }
    @{ Id='wrong-body'; Error='b-entry/B:1 body identity mismatch'; Change={
        param($t) (Get-BObservation $t b-entry).bodyId = 'other-body' } }
    @{ Id='wrong-epoch'; Error='Unexpected recipient b-clean-rejoin/B:1'; Change={
        param($t) (Get-BObservation $t b-clean-rejoin).epoch = 1 } }
    @{ Id='reused-clean-process'; Error='b-clean-rejoin/B:2 confirmed tick or process mismatch'; Change={
        param($t) (Get-BObservation $t b-clean-rejoin).process = 'p-b' } }
    @{ Id='aliased-clean-process'; Error='Process identities must be distinct'; Change={
        param($t) $t.processes.BClean = $t.processes.B } }
    @{ Id='reused-process'; Error='b-crash-rejoin/B:3 confirmed tick or process mismatch'; Change={
        param($t) (Get-BObservation $t b-crash-rejoin).process = 'p-b' } }
    @{ Id='hidden-position-leak'; Error='position-hidden/B:1 confirmed state mismatch'; Change={
        param($t) (Get-BObservation $t position-hidden).positionMm = @(3,0,0) } }
    @{ Id='hidden-contact-cue'; Error='contact-hidden/B:1 cue mismatch'; Change={
        param($t) (Get-BObservation $t contact-hidden).cueIds = @('third') } }
    @{ Id='wrong-owner'; Error='contention-a/B:1 confirmed state mismatch'; Change={
        param($t) (Get-BObservation $t contention-a).owner = 'B' } }
    @{ Id='partial-effect'; Error='bad-second-command rejected request changed the body revision'; Change={
        param($t) ($t.authority | Where-Object sample -CEQ 'bad-second-command').revision = 10 } }
    @{ Id='rejoin-cue'; Error='b-clean-rejoin/B:2 cue mismatch'; Change={
        param($t) (Get-BObservation $t b-clean-rejoin).cueIds = @('first') } }
    @{ Id='repeat-contact'; Error='b-entry duplicate authority cue first'; Change={
        param($t) ($t.authority | Where-Object sample -CEQ 'b-entry').cueIds = @('first') } }
    @{ Id='bad-number'; Error='b-entry/B:1 invalid revision'; Change={
        param($t) (Get-BObservation $t b-entry).revision = '9' } }
    @{ Id='loss'; Error='Missing or dropped trace records'; Change={
        param($t) $t.droppedRecords = 1 } }
    @{ Id='missing-loss-accounting'; Error='Missing or dropped trace records'; Change={
        param($t) $t.Remove('droppedRecords') } }
    @{ Id='wrong-platform'; Error='Wrong trace schema or scope'; Change={
        param($t) $t.scope = 'linux-headless' } }
)

foreach ($case in $cases) {
    $trace = New-LiveTrace
    & $case.Change $trace
    $message = $null
    try { $null = Compare-LiveObservation $trace } catch { $message = $_.Exception.Message }
    if ($message -cne $case.Error) { throw "$($case.Id): expected '$($case.Error)', observed '$message'" }
    "PASS $($case.Id)"
}
