#Requires -Version 7.2
[CmdletBinding()]
param([string] $TracePath)

function Test-LiveWholeNumber($Value) {
    $Value -is [int] -or $Value -is [long]
}

function Assert-LiveId($Value, [string] $Field) {
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z') {
        throw "$Field must be an opaque ID"
    }
}

function Assert-LiveSnapshot($Row, [string] $Body, [string] $Where) {
    if ($Row -isnot [System.Collections.IDictionary] -or $Row.bodyId -cne $Body) {
        throw "$Where body identity mismatch"
    }
    foreach ($field in 'tick','revision','contacts') {
        if (!(Test-LiveWholeNumber $Row[$field]) -or $Row[$field] -lt 0) {
            throw "$Where invalid $field"
        }
    }
    if ($Row.owner -cnotin 'none','A','B') { throw "$Where invalid owner" }
    if ($Row.positionMm -isnot [array] -or $Row.positionMm.Count -ne 3) {
        throw "$Where invalid positionMm"
    }
    foreach ($axis in $Row.positionMm) {
        if (!(Test-LiveWholeNumber $axis)) { throw "$Where invalid positionMm coordinate" }
    }
    if ($Row.cueIds -isnot [array]) { throw "$Where missing cueIds array" }
    foreach ($cue in $Row.cueIds) { Assert-LiveId $cue "$Where cue" }
}

function Compare-LiveObservation([System.Collections.IDictionary] $Trace) {
    $expected = Import-PowerShellDataFile "$PSScriptRoot/expected.psd1"
    if (!(Test-LiveWholeNumber $Trace.schemaVersion) -or $Trace.schemaVersion -ne $expected.SchemaVersion -or
        $Trace.scope -cne $expected.Scope) {
        throw 'Wrong trace schema or scope'
    }
    foreach ($field in 'runId','sessionId','bodyId') { Assert-LiveId $Trace[$field] $field }
    if (!(Test-LiveWholeNumber $Trace.droppedRecords) -or $Trace.droppedRecords -ne 0) {
        throw 'Missing or dropped trace records'
    }
    if ($Trace.processes -isnot [System.Collections.IDictionary]) { throw 'Missing process identities' }
    $roles = @('authority') + @($expected.ProcessByRecipient.Values)
    $processIds = foreach ($role in $roles) {
        Assert-LiveId $Trace.processes[$role] "Process $role"
        $Trace.processes[$role]
    }
    if (@($processIds | Sort-Object -CaseSensitive -Unique).Count -ne $roles.Count) {
        throw 'Process identities must be distinct'
    }
    if ($Trace.authority -isnot [array] -or $Trace.recipients -isnot [array]) {
        throw 'Missing authority or recipient arrays'
    }

    # Independent Full oracle in mm, derived from the accepted ten-millimetre steps.
    $xBySample = @{
        'a-baseline'=-100; 'a-entry'=10; 'a-held-inside'=10; 'a-exit'=100; 'b-first-join'=100
        'b-entry'=-10; 'b-exit'=-100; 'contention-a'=-110; 'contention-b'=-90; 'repeated-input'=-90
        'addon-disabled'=-90; 'movement-denied'=-90; 'position-hidden'=-80; 'contact-hidden'=-60
        'grants-restored'=100; 'expired-generation'=100; 'bad-second-command'=100; 'bad-worker-reply'=100
        'worker-interrupted'=100; 'fresh-worker-control'=110; 'b-clean-away'=120; 'b-clean-rejoin'=120
        'b-holds-before-crash'=130; 'b-crash-away'=140; 'b-crash-rejoin'=140
    }
    $samples = @{}
    foreach ($sample in $expected.Samples) { $samples[$sample.Id] = $sample }
    $observed = @{}
    foreach ($row in $Trace.recipients) {
        if ($row -isnot [System.Collections.IDictionary]) { throw 'Invalid recipient row' }
        Assert-LiveId $row.sample 'Recipient sample'
        if ($row.recipient -cnotin 'A','B' -or !(Test-LiveWholeNumber $row.epoch) -or $row.epoch -lt 1) {
            throw "Invalid recipient identity at $($row.sample)"
        }
        $recipient = "$($row.recipient):$($row.epoch)"
        $key = "$($row.sample)/$recipient"
        $sample = $samples[$row.sample]
        if (!$sample -or $sample.Id -cne $row.sample -or $recipient -cnotin $sample.To) {
            throw "Unexpected recipient $key"
        }
        if ($observed.ContainsKey($key)) { throw "Duplicate recipient $key" }
        $observed[$key] = $row
    }

    if ($Trace.authority.Count -ne $expected.Samples.Count) { throw 'Missing or extra authority samples' }
    $allCues = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $previous = $null
    for ($i = 0; $i -lt $expected.Samples.Count; $i++) {
        $sample = $expected.Samples[$i]
        $hostRow = $Trace.authority[$i]
        $where = $sample.Id
        Assert-LiveSnapshot $hostRow $Trace.bodyId "$where authority"
        if ($hostRow.runId -cne $Trace.runId -or $hostRow.sessionId -cne $Trace.sessionId -or
            $hostRow.process -cne $Trace.processes.authority) { throw "$where authority provenance mismatch" }
        if ($hostRow.sample -cne $where -or $hostRow.owner -cne $sample.Owner) {
            throw "$where authority sample or owner mismatch"
        }
        if (!$xBySample.ContainsKey($where) -or $hostRow.positionMm[0] -ne $xBySample[$where] -or
            $hostRow.positionMm[1] -ne 0 -or $hostRow.positionMm[2] -ne 0) {
            throw "$where authority position differs from the authored lane"
        }
        if ($hostRow.cueIds.Count -ne $sample.Begins) { throw "$where unexpected authority contact cues" }
        foreach ($cue in $hostRow.cueIds) {
            if (!$allCues.Add($cue)) { throw "$where duplicate authority cue $cue" }
        }
        if (!$previous) {
            if ($hostRow.contacts -ne 0) { throw "$where baseline contact count must be zero" }
        } else {
            if ($hostRow.tick -le $previous.tick -or $hostRow.revision -lt $previous.revision -or
                ($hostRow.contacts - $previous.contacts) -ne $sample.Begins) {
                throw "$where authority tick, revision or contact progression mismatch"
            }
            $same = ($hostRow.positionMm -join ',') -ceq ($previous.positionMm -join ',')
            if (!$same -and $hostRow.revision -eq $previous.revision) {
                throw "$where changed position without revising the body"
            }
            if (($sample.Motion -ceq 'still' -and !$same) -or
                ($sample.Motion -ceq 'move' -and $same) -or
                ($sample.Motion -ceq 'right' -and $hostRow.positionMm[0] -le $previous.positionMm[0]) -or
                $hostRow.positionMm[1] -ne $previous.positionMm[1] -or
                $hostRow.positionMm[2] -ne $previous.positionMm[2]) {
                throw "$where authority X-lane motion mismatch"
            }
            if ($where -cin 'repeated-input','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted' -and
                $hostRow.revision -ne $previous.revision) {
                throw "$where rejected request changed the body revision"
            }
        }
        foreach ($wanted in $sample.To) {
            $key = "$where/$wanted"
            if (!$observed.ContainsKey($key)) { throw "Missing recipient $key" }
            $row = $observed[$key]
            Assert-LiveSnapshot $row $Trace.bodyId $key
            $role = $expected.ProcessByRecipient[$wanted]
            if ($row.runId -cne $Trace.runId -or $row.sessionId -cne $Trace.sessionId) { throw "$key recipient provenance mismatch" }
            if ($row.tick -ne $hostRow.tick -or $row.process -cne $Trace.processes[$role]) {
                throw "$key confirmed tick or process mismatch"
            }
            $position = if ($row.recipient -cin $sample.HidePosition) { @(0,0,0) } else { $hostRow.positionMm }
            $contactHidden = $row.recipient -cin $sample.HideContact
            $contacts = if ($contactHidden) { 0 } else { $hostRow.contacts }
            $cues = if (!$contactHidden -and $row.recipient -cnotin $sample.Baseline) { $hostRow.cueIds }
            if (($row.positionMm -join ',') -cne ($position -join ',') -or
                $row.owner -cne $hostRow.owner -or $row.revision -ne $hostRow.revision -or $row.contacts -ne $contacts) {
                throw "$key confirmed state mismatch"
            }
            if (($row.cueIds -join ',') -cne ($cues -join ',')) { throw "$key cue mismatch" }
        }
        $previous = $hostRow
    }
    [pscustomobject]@{
        Result = 'pass'; Scope = $Trace.scope; RunId = $Trace.runId; SessionId = $Trace.sessionId
        AuthoritySamples = $Trace.authority.Count; RecipientSamples = $Trace.recipients.Count
    }
}

if ($TracePath) {
    $trace = Get-Content -LiteralPath $TracePath -Raw -ErrorAction Stop | ConvertFrom-Json -AsHashtable -Depth 20 -ErrorAction Stop
    if ($trace -isnot [System.Collections.IDictionary]) { throw 'Expected one trace object' }
    Compare-LiveObservation $trace
} elseif ($MyInvocation.InvocationName -ne '.') {
    throw 'Supply -TracePath for a normalized LIVE-01 capture'
}
