#Requires -Version 7.2

function Convert-LiveNativeBits($Bits) {
    if ($Bits -isnot [string] -or $Bits -cnotmatch '\A[0-7][0-9A-F]{15}\z' -or $Bits.StartsWith('7FF')) {
        throw 'Expected canonical finite nonnegative binary64 seconds bits'
    }
    # Unsigned bit ordering equals numeric ordering in this finite nonnegative domain.
    [Convert]::ToUInt64($Bits, 16)
}

function Test-LiveNativePositiveInteger($Value) {
    ($Value -is [int] -or $Value -is [long]) -and $Value -gt 0
}

function Read-LiveNativeBeforeExpiry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary] $Binding,
        [Parameter(Mandatory)][Collections.IDictionary] $Journal,
        [Parameter(Mandatory)][Collections.IDictionary] $Claim
    )

    if (!(Test-LiveNativePositiveInteger $Claim.Schema) -or $Claim.Schema -ne 2 -or
        $Claim.Domain -cne 'native-binary64-seconds') { throw 'Unsupported exact snapshot schema or domain' }
    foreach ($key in 'Run','Session','Host','ClockInstance','ClockEpoch','OldPeer','OldEpoch','NewPeer','NewEpoch','Player','OldProcess','NewProcess') {
        if (!(Test-LiveNativePositiveInteger $Binding[$key])) { throw "Missing reviewed tuple field $key" }
    }
    if ($Binding.OldPeer -eq $Binding.NewPeer -or $Binding.OldEpoch -ge $Binding.NewEpoch -or
        @($Binding.Host,$Binding.OldProcess,$Binding.NewProcess | Sort-Object -Unique).Count -ne 3) {
        throw 'Role, peer or generation identities are aliased'
    }
    $header = $Journal.Header
    $footer = $Journal.Footer
    $rows = $Journal.Rows
    if ($header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or
        $header.runId -ne $Binding.Run -or $header.sessionId -ne $Binding.Session -or $header.process -ne $Binding.Host) {
        throw 'Authority journal identity differs from reviewed tuple'
    }
    if ($rows -isnot [array] -or !$rows.Count -or $footer.kind -cne 'end' -or
        $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.written -ne $rows.Count -or $footer.attempted -ne $rows.Count -or
        $footer.droppedRecords -ne 0 -or $footer.incompleteTicks -ne 0 -or $footer.workerTelemetryDrops -ne 0 -or
        $rows[-1].kind -cne 'hostStop' -or $rows[-1].appExitCode -ne 0 -or $rows[-1].tick -ne $footer.lastTick) {
        throw 'Authority journal is incomplete or has losses'
    }

    for ($i=0; $i -lt $rows.Count; $i++) {
        if (!(Test-LiveNativePositiveInteger $rows[$i].sequence) -or $rows[$i].sequence -ne $i+1) {
            throw 'Authority outer sequence is missing, duplicated or reordered'
        }
    }
    foreach ($field in 'OriginalRef','RetirementRef','AdmissionRef') {
        if ($null -eq $Claim[$field]) { return @{Status='unavailable'; Reason="Missing $field"} }
        if (!(Test-LiveNativePositiveInteger $Claim[$field]) -or $Claim[$field] -gt $rows.Count) {
            throw "Invalid authority row reference: $field"
        }
    }
    if ($Claim.OriginalRef -ge $Claim.RetirementRef -or $Claim.RetirementRef -ge $Claim.AdmissionRef) {
        throw 'Referenced authority lifecycle order differs'
    }
    $original = $rows[$Claim.OriginalRef-1]
    $retired = $rows[$Claim.RetirementRef-1]
    $admitted = $rows[$Claim.AdmissionRef-1]
    if ($original.kind -cne 'admittedPeer' -or $retired.kind -cne 'retiredPeer' -or
        $admitted.kind -cne 'admittedPeer' -or $retired.reason -cne 'replacement' -or
        $original.peer -ne $Binding.OldPeer -or $retired.peer -ne $Binding.OldPeer -or $admitted.peer -ne $Binding.NewPeer -or
        $original.epoch -ne $Binding.OldEpoch -or $retired.epoch -ne $Binding.OldEpoch -or $admitted.epoch -ne $Binding.NewEpoch -or
        $original.player -ne $Binding.Player -or $retired.player -ne $Binding.Player -or $admitted.player -ne $Binding.Player) {
        throw 'Referenced rows do not prove the matching replacement lifecycle'
    }
    foreach ($event in $original,$retired,$admitted) {
        foreach ($field in 'tick','peer','epoch','player') {
            if (!(Test-LiveNativePositiveInteger $event[$field])) { throw "Missing typed observed lifecycle $field" }
        }
        $duplicates = @($rows | Where-Object { $_.kind -ceq $event.kind -and $_.peer -eq $event.peer -and $_.epoch -eq $event.epoch })
        if ($duplicates.Count -ne 1) { throw 'Ambiguous native lifecycle row' }
    }
    if ($original.tick -gt $retired.tick -or $retired.tick -gt $admitted.tick) {
        throw 'Observed lifecycle ticks are reversed'
    }

    $snapshot = $retired.nativeSnapshot
    $retirementPoint = $retired.nativePoint
    $admissionPoint = $admitted.nativePoint
    if ($snapshot -and $snapshot.timerState -cne 'active' -and
        ($null -ne $snapshot.deadlineBits -or $null -ne $Claim.DeadlineBits)) {
        throw 'Inactive timer carries a claimed deadline'
    }
    if (!$snapshot -or $snapshot.timerState -cne 'active' -or !$retirementPoint -or !$admissionPoint -or
        $null -eq $snapshot.deadlineBits -or $null -eq $retirementPoint.bits -or $null -eq $admissionPoint.bits -or
        $null -eq $Claim.DeadlineBits -or $null -eq $Claim.RetirementBits -or $null -eq $Claim.AdmissionBits) {
        return @{Status='unavailable'; Reason='Missing active snapshot or exact event point'}
    }
    if ($snapshot.kind -cne 'in-force-at-retirement' -or $retirementPoint.kind -cne 'event-point' -or
        $admissionPoint.kind -cne 'event-point') { throw 'Native witness is not an exact event observation' }
    if (!(Test-LiveNativePositiveInteger $admissionPoint.retirementRef) -or $admissionPoint.retirementRef -ne $retired.sequence) { throw 'Native admission refers to a different retirement' }
    foreach ($witness in $original,$snapshot,$retirementPoint,$admissionPoint) {
        if (!(Test-LiveNativePositiveInteger $witness.clockInstance) -or !(Test-LiveNativePositiveInteger $witness.clockEpoch) -or
            $witness.clockInstance -ne $Binding.ClockInstance -or $witness.clockEpoch -ne $Binding.ClockEpoch) {
            throw 'Native clock is absent or differs across observations'
        }
    }

    $deadline = Convert-LiveNativeBits $snapshot.deadlineBits
    $r = Convert-LiveNativeBits $retirementPoint.bits
    $a = Convert-LiveNativeBits $admissionPoint.bits
    if ($Claim.DeadlineBits -cne $snapshot.deadlineBits -or $Claim.RetirementBits -cne $retirementPoint.bits -or
        $Claim.AdmissionBits -cne $admissionPoint.bits) { throw 'Claim substitutes exact bits under a journal reference' }
    if ($r -gt $a) { throw 'Native event points reverse the observed lifecycle order' }

    @{
        Status=if ($r -lt $deadline -and $a -lt $deadline) {'before'} else {'not-before'}
        RetirementBefore=($r -lt $deadline); AdmissionBefore=($a -lt $deadline)
        RetirementRef=$retired.sequence; AdmissionRef=$admitted.sequence
    }
}
