#Requires -Version 7.2
# Pure candidate. The caller must bind all inputs to the original recorded sources.

function Assert-ContactOriginalRole($Run, $Role, $Proof, [long] $ByTick) {
    $process = $Proof.Record.identity
    $epoch = $Proof.Record.baselineEpoch
    $log = "client-$($Role.ToLowerInvariant()).log"
    $phase = $Proof.Phase
    $header = $Proof.Header
    $slot = $Proof.Slot
    $first = @(Read-LiveProtocolClient $Proof.Lines | Select-Object -First 1)
    $originalIntegers = @($Proof.Record.attempt,$header.schemaVersion,$header.runId,$header.sessionId,$header.process,
        $phase.attempt,$phase.process,$phase.epoch,$phase.line,$phase.tick,$slot.HostProcess,$slot.Process,$slot.Epoch)
    if (@($originalIntegers | Where-Object { ($_ -isnot [int] -and $_ -isnot [long]) -or $_ -le 0 }).Count -or
        $process -isnot [long] -or $process -le 0 -or $process -eq $Run.HostProcess -or
        $epoch -isnot [long] -or $epoch -le 0 -or
        $Proof.Record.role -cne $Role -or $Proof.Record.attempt -ne 1 -or $Proof.Record.log -cne $log -or
        $header.kind -cne 'capture' -or $header.schemaVersion -ne 1 -or $header.role -cne 'client' -or
        $header.runId -cne $Run.NativeId -or $header.sessionId -cne $Run.Session -or $header.process -cne $process -or
        $phase.signal -cne "contact-$($Role.ToLowerInvariant())-baseline" -or $phase.role -cne $Role -or
        $phase.attempt -ne 1 -or $phase.process -cne $process -or $phase.log -cne $log -or $phase.epoch -cne $epoch -or
        $first.Count -ne 1 -or !$first[0].baseline -or $first[0].epoch -ne $epoch -or
        $phase.line -cne $first[0].line -or $phase.tick -cne $first[0].tick -or $phase.tick -gt $ByTick) {
        throw "Contact trial requires the original $Role baseline in its own capture prefix."
    }
    if ($slot.RunId -cne $Run.RunId -or $slot.HostProcess -cne $Run.HostProcess -or $slot.Participant -cne "${Role}:1" -or
        $slot.Process -cne $process -or $slot.Epoch -cne $epoch -or $slot.Player -isnot [long] -or
        $slot.Player -cne $Run.ReviewedSlots[$Role] -or $slot.SourceRef -isnot [string] -or !$slot.SourceRef) {
        throw "Contact trial has no matching fixed slot observation for ${Role}:1."
    }
    [ordered]@{ Process=$process; Epoch=$epoch; Player=$slot.Player; Line=$first[0].line; Tick=$first[0].tick
        Body=$first[0].bodyId; SourceRef="${log}:$($first[0].line)"; SlotRef=$slot.SourceRef }
}

function Resolve-ContactTrialPassiveB($Plan, $Run, $B) {
    $slots = $Run.ReviewedSlots
    if ($Run.Scope -cne 'ContactDenial' -or $Run.RunId -cne $Plan.RunId -or
        $Run.NativeId -isnot [long] -or $Run.NativeId -le 0 -or $Run.Session -isnot [long] -or $Run.Session -le 0 -or
        $Run.HostProcess -isnot [long] -or $Run.HostProcess -le 0 -or
        $slots.A -isnot [long] -or $slots.A -le 0 -or $slots.B -isnot [long] -or $slots.B -le 0 -or
        $slots.A -eq $slots.B -or $Run.SlotReviewRef -isnot [string] -or !$Run.SlotReviewRef -or
        $Plan.AnchorTick -isnot [long] -or $Plan.FirstOfferTick -isnot [long] -or
        $Plan.FirstOfferTick -ne ($Plan.AnchorTick + 24) -or $Plan.InputLeadTicks -ne 6 -or
        $Plan.ClientA.Participant -cne 'A:1' -or $Plan.ClientB.Participant -cne 'B:1' -or
        $null -ne $Plan.ClientB.Bytes -or $Plan.ClientB.Sha256 -or $Plan.ClientB.FileName -or $B.ScriptSha256 -or $null -ne $B.ScriptBytes) {
        throw 'Contact trial needs reviewed B-first fixed roles and an original passive B.'
    }
    if ($B.Lines -cmatch '\Aclient_input ') { throw 'Passive B emitted original client input.' }
    Assert-ContactOriginalRole $Run 'B' $B $Plan.FirstOfferTick
}

function Confirm-ContactTrialFirstOffer($Plan, $Run, $B, $Gate, $A, $AStart, [byte[]] $ScriptBytes) {
    $baselineB = Resolve-ContactTrialPassiveB $Plan $Run $B
    if ($Gate.Kind -cne 'B:1-baseline-bound' -or $Gate.RunId -cne $Run.RunId -or $Gate.HostProcess -isnot [long] -or $Gate.HostProcess -cne $Run.HostProcess -or
        $Gate.Process -isnot [long] -or $Gate.Process -cne $baselineB.Process -or $Gate.BaselineRef -cne $baselineB.SourceRef -or $Gate.SlotRef -cne $baselineB.SlotRef -or
        $Gate.SourceRef -isnot [string] -or !$Gate.SourceRef -or $Gate.Ordinal -isnot [long] -or $Gate.Ordinal -le 0) {
        throw 'Contact trial is missing the original launcher B-before-A barrier.'
    }

    $baselineA = Assert-ContactOriginalRole $Run 'A' $A $Plan.FirstOfferTick
    if ($baselineA.Process -eq $baselineB.Process -or $baselineA.Epoch -eq $baselineB.Epoch -or
        $baselineA.Body -cne $baselineB.Body -or $baselineA.SlotRef -ceq $baselineB.SlotRef -or
        $AStart.Kind -cne 'A:1-started' -or $AStart.RunId -cne $Run.RunId -or $AStart.HostProcess -isnot [long] -or $AStart.HostProcess -cne $Run.HostProcess -or
        $AStart.Process -isnot [long] -or $AStart.Process -cne $baselineA.Process -or $AStart.SourceRef -cne $Gate.SourceRef -or
        $AStart.FromB -cne $Gate.BaselineRef -or $AStart.Ordinal -isnot [long] -or $AStart.Ordinal -le $Gate.Ordinal) {
        throw 'Contact trial did not bind passive B before starting the original A.'
    }
    $scriptHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ScriptBytes))
    if ($scriptHash -cne $Plan.ClientA.Sha256 -or $AStart.ScriptSha256 -cne $scriptHash) {
        throw 'Contact trial A start differs from the pinned script bytes.'
    }
    for ($i=0; $i -lt $A.Lines.Count; $i++) {
        $line = $A.Lines[$i]
        if (!$line.StartsWith('client_input ',[StringComparison]::Ordinal)) { continue }
        if ($line -cnotmatch '\Aclient_input local_us=[0-9]+ epoch=([1-9][0-9]*) sequence=1 confirmed_tick=([0-9]+) target_tick=([0-9]+) action=take\z' -or
            [long]$Matches[1] -ne $baselineA.Epoch -or [long]$Matches[2] -ne $Plan.FirstOfferTick -or
            [long]$Matches[3] -ne ($Plan.FirstOfferTick + $Plan.InputLeadTicks) -or $i+1 -le $baselineA.Line) {
            throw 'Contact trial A baseline did not precede its exact first offer in the original producer.'
        }
        return [ordered]@{ A=$baselineA; B=$baselineB; GateSource=$Gate.SourceRef; GateOrdinal=$Gate.Ordinal
            AStartOrdinal=$AStart.Ordinal; FirstOfferRef="$($A.Record.log):$($i+1)"; OfferTick=$Plan.FirstOfferTick; ScriptSha256=$scriptHash }
    }
    throw 'Contact trial has no first offer in the original A producer.'
}
