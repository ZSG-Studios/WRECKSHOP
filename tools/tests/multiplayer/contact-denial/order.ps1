# Pure normalized intake. The caller independently resolves the original bytes,
# source loss, Windows boot/run custody and actual role-to-slot witnesses.
function Get-ContactQpcBounds($Raw) {
    if ($Raw -isnot [long] -or $Raw -le 0L -or $Raw -eq [long]::MaxValue) {
        throw 'Unavailable valid signed QPC interval.'
    }
    @{Lower=$Raw-1L; Upper=$Raw+1L}
}

function Assert-ContactQpcSample($Sample,$Domain,$Original,[string]$Kind) {
    if ($Sample.Kind -isnot [string] -or $Sample.Kind -cne $Kind -or
        $Sample.DomainRef -isnot [string] -or $Sample.DomainRef -cne $Domain.DomainRef -or
        $Sample.StreamRef -isnot [string] -or $Sample.StreamRef -cne $Original.StreamRef -or
        $Sample.Process -isnot [long] -or $Sample.Process -ne $Original.Process -or
        $Sample.Epoch -isnot [long] -or $Sample.Epoch -ne $Original.Epoch -or
        $Sample.Frequency -isnot [long] -or $Sample.Frequency -ne $Domain.Frequency -or
        $Sample.SampleRef -isnot [string] -or !$Sample.SampleRef -or
        $Sample.Line -isnot [long] -or $Sample.Line -le 0) {
        throw "Unavailable bound presenter sample: $Kind"
    }
    $bounds=Get-ContactQpcBounds $Sample.Raw
    if ($Sample.Lower -isnot [long] -or $Sample.Lower -ne $bounds.Lower -or
        $Sample.Upper -isnot [long] -or $Sample.Upper -ne $bounds.Upper) {
        throw 'Unavailable exact retained QPC bounds.'
    }
    $bounds
}

function Assert-LiveContactDenialQpcOrder($Anchor,$Baselines,$Scripts,$Binding,$Evidence) {
    $q = $Evidence.QpcOrder
    if ($q -isnot [Collections.IDictionary] -or $Evidence.Contains('CausalOrder') -or $Evidence.Contains('LaunchOrder')) {
        throw 'Expected one independent Windows QPC order witness.'
    }
    $plan = Assert-LiveContactDenialInputs $Anchor $Baselines $Scripts
    $domain = $q.Domain
    if ($domain.Platform -isnot [string] -or $domain.Platform -cne 'Windows' -or
        $domain.Clock -isnot [string] -or $domain.Clock -cne 'QPC' -or
        $domain.DomainRef -isnot [string] -or !$domain.DomainRef -or
        $domain.DomainRef -cne $Evidence.BaselineOrderRef -or
        $domain.VerifiedSameBoot -isnot [bool] -or !$domain.VerifiedSameBoot -or
        $domain.RunId -isnot [string] -or $domain.RunId -cne $plan.RunId -or $domain.Run -isnot [long] -or $domain.Run -ne $Binding.Run -or
        $domain.Session -isnot [long] -or $domain.Session -ne $Binding.Session -or
        $domain.HostProcess -isnot [long] -or $domain.HostProcess -ne $Binding.HostProcess -or
        $domain.Frequency -isnot [long] -or $domain.Frequency -le 0) {
        throw 'Unavailable independently verified Windows QPC domain.'
    }
    if ($Evidence.SlotReviewRef -isnot [string] -or !$Evidence.SlotReviewRef) {
        throw 'Unavailable independent original slot verification.'
    }
    $aStream=$q.A.StreamRef
    $bStream=$q.B.StreamRef
    if ($aStream -isnot [string] -or !$aStream -or $aStream -cne $aStream.Trim() -or
        $bStream -isnot [string] -or !$bStream -or $bStream -cne $bStream.Trim() -or $aStream -ieq $bStream) {
        throw 'Expected distinct retained original A and B streams.'
    }
    $bounds=@{}
    foreach ($role in 'A','B') {
        $original=$q[$role]
        $retained=$Evidence.OriginalLines[$role]
        $baseline=$Baselines | Where-Object Participant -CEQ ('{0}:1' -f $role)
        $identity=$Binding.Roles[$role]
        $slot=if($role -ceq 'A'){1L}else{2L}
        if ($original.SlotReviewRef -isnot [string] -or $original.SlotReviewRef -cne $Evidence.SlotReviewRef -or
            $original.SlotWitnessRef -isnot [string] -or !$original.SlotWitnessRef -or
            $original.Slot -isnot [long] -or $original.Slot -ne $slot -or
            $original.Player -isnot [long] -or $original.Player -ne $identity.Player -or
            $original.Participant -isnot [string] -or $original.Participant -cne $baseline.Participant -or
            $original.Process -isnot [long] -or $original.Process -ne $baseline.Process -or $original.Process -ne $identity.Process -or
            $original.Epoch -isnot [long] -or $original.Epoch -le 0 -or $original.Epoch -ne $baseline.Epoch -or $original.Epoch -ne $identity.Epoch -or
            $original.StreamRef -cne $retained.SourceRef -or $retained.BaselineRef -cne $baseline.SourceRef) {
            throw "Unavailable original slot or stream binding: $role"
        }
        $offerCount=if($role -ceq 'A'){1L}else{0L}
        if ($original.Complete -isnot [bool] -or !$original.Complete -or
            $original.Lost -isnot [long] -or $original.Lost -ne 0 -or
            $original.AdditionalBaselines -isnot [long] -or $original.AdditionalBaselines -ne 0 -or
            $original.FirstOfferCount -isnot [long] -or $original.FirstOfferCount -ne $offerCount) {
            throw "Unavailable complete original presenter evidence: $role"
        }
        $sample=$original.Baseline
        $bounds[$role]=Assert-ContactQpcSample $sample $domain $original 'PostBaseline'
        if ($sample.ViewInstalled -isnot [bool] -or !$sample.ViewInstalled) {
            throw "Unavailable original installed baseline view: $role"
        }
        if ($sample.Tick -isnot [long] -or $sample.Tick -le 0 -or
            $sample.RecordRef -isnot [string] -or $sample.RecordRef -cne $baseline.SourceRef -or
            $sample.Line -ne $retained.BaselineLine -or
            $sample.Line -ne $baseline.Line -or $sample.Tick -ne $baseline.Tick -or
            $sample.BodyId -isnot [string] -or $sample.BodyId -cne $baseline.BodyId) {
            throw "Unavailable original baseline coordinates: $role"
        }
    }
    if ($q.A.SlotWitnessRef -ieq $q.B.SlotWitnessRef -or $q.A.Player -eq $q.B.Player -or $q.A.Epoch -eq $q.B.Epoch) {
        throw 'Unavailable distinct original slot witnesses.'
    }
    # The pinned, LF-terminated script supplies one public input per row.
    # Compare the independently counted complete stdout inventory, never synthesize it.
    $authoredCount=[Text.Encoding]::ASCII.GetString($plan.ClientA.Bytes).Split([char]10).Count - 1
    if ($q.A.ObservedInputCount -isnot [long] -or $q.A.ObservedInputCount -ne $authoredCount) {
        throw 'Original A input inventory differs from the contact script.'
    }
    $offer=$q.A.FirstOffer
    $first=Assert-ContactQpcSample $offer $domain $q.A 'PreOffer'
    if ($q.B.ObservedInputCount -isnot [long] -or $q.B.ObservedInputCount -ne 0L -or
        $offer.WriterReturned -isnot [bool] -or !$offer.WriterReturned -or $null -ne $q.B.FirstOffer -or $offer.Line -le $q.A.Baseline.Line -or
        $offer.RecordRef -isnot [string] -or !$offer.RecordRef -or $offer.RecordRef -cin $Baselines.SourceRef -or
        $offer.Sequence -isnot [long] -or $offer.Sequence -ne 1L -or
        $offer.AfterTick -isnot [long] -or $offer.AfterTick -ne $plan.FirstOfferTick -or
        $offer.ConfirmedTick -isnot [long] -or $offer.ConfirmedTick -ne $plan.FirstOfferTick -or $offer.TargetTick -isnot [long] -or
        $offer.TargetTick -ne ($plan.FirstOfferTick+$plan.InputLeadTicks) -or
        $offer.Action -isnot [string] -or $offer.Action -cne 'take' -or
        $offer.ScriptSha256 -isnot [string] -or $offer.ScriptSha256 -cne $plan.ClientA.Sha256) {
        throw 'Unavailable original A first offer and passive B.'
    }
    # The retained stdout projection has no after_tick field. Compare that
    # producer coordinate to the independently pinned script eligibility above.
    $physical = $Evidence.OriginalLines.A.FirstOffer
    if ($physical -isnot [Collections.IDictionary] -or
        $physical.RecordRef -isnot [string] -or $physical.RecordRef -cne $offer.RecordRef -or
        $physical.StreamRef -isnot [string] -or $physical.StreamRef -cne $aStream -or
        $physical.Process -isnot [long] -or $physical.Process -ne $offer.Process -or
        $physical.Epoch -isnot [long] -or $physical.Epoch -ne $offer.Epoch -or
        $physical.Line -isnot [long] -or $physical.Line -ne $offer.Line -or
        $Evidence.OriginalLines.A.CueLine -isnot [long] -or $physical.Line -ge $Evidence.OriginalLines.A.CueLine -or
        $physical.Sequence -isnot [long] -or $physical.Sequence -ne $offer.Sequence -or
        $physical.ConfirmedTick -isnot [long] -or $physical.ConfirmedTick -ne $offer.ConfirmedTick -or
        $physical.TargetTick -isnot [long] -or $physical.TargetTick -ne $offer.TargetTick -or
        $physical.Action -isnot [string] -or $physical.Action -cne $offer.Action) {
        throw 'Unavailable matching original physical A offer.'
    }
    if ($q.A.Baseline.SampleRef -ieq $q.B.Baseline.SampleRef -or $offer.SampleRef -iin @($q.A.Baseline.SampleRef,$q.B.Baseline.SampleRef)) {
        throw 'Unavailable distinct retained QPC samples.'
    }
    if ($bounds.A.Upper -ge $first.Lower -or $bounds.B.Upper -ge $first.Lower) {
        throw 'Unavailable strict baseline-before-offer QPC separation.'
    }
    [pscustomobject]@{
        Plan=$plan
        CausalEvidence=[pscustomobject]@{
            DomainRef=$domain.DomainRef; Frequency=$domain.Frequency; SlotReviewRef=$Evidence.SlotReviewRef
            AStreamRef=$aStream; BStreamRef=$bStream
            APostBaselineRef=$q.A.Baseline.SampleRef; BPostBaselineRef=$q.B.Baseline.SampleRef
            APreOfferRef=$offer.SampleRef; AFirstOfferRef=$offer.RecordRef
            AViewInstalled=$q.A.Baseline.ViewInstalled; BViewInstalled=$q.B.Baseline.ViewInstalled
            AOfferAfterTick=$offer.AfterTick; AOfferConfirmedTick=$offer.ConfirmedTick; AOfferTargetTick=$offer.TargetTick
            ABaselineBounds=$bounds.A; BBaselineBounds=$bounds.B; FirstOfferBounds=$first
        }
    }
}
