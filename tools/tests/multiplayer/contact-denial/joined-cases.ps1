$ErrorActionPreference='Stop'
. "$PSScriptRoot/encounter-cases.ps1"
$evidence.Remove('CausalOrder')
$evidence.BaselineOrderRef='synthetic-boot-run-domain'
$evidence.SlotReviewRef='synthetic-independent-slot-review'
$q=@{
    Domain=@{Platform='Windows';Clock='QPC';DomainRef=$evidence.BaselineOrderRef;VerifiedSameBoot=$true
        RunId=$anchor.RunId;Run=81L;Session=82L;HostProcess=9L;Frequency=10000000L}
}
foreach($role in 'A','B'){
    $baseline=$baselines | Where-Object Participant -CEQ ('{0}:1' -f $role)
    $isA=$role -ceq 'A'
    $slot=if($isA){1L}else{2L}
    $q[$role]=@{
        SlotReviewRef=$evidence.SlotReviewRef;SlotWitnessRef="synthetic-slot-$role";Slot=$slot
        Player=[long]$f.Binding.Roles[$role].Player;Participant=$baseline.Participant
        Process=$baseline.Process;Epoch=$baseline.Epoch;StreamRef=$f.OriginalLines[$role].SourceRef
        Complete=$true;Lost=0L;ObservedInputCount=0L;AdditionalBaselines=0L;FirstOfferCount=(2L-$slot)
        Baseline=@{Kind='PostBaseline';DomainRef=$evidence.BaselineOrderRef
            StreamRef=$f.OriginalLines[$role].SourceRef;Process=$baseline.Process;Epoch=$baseline.Epoch
            SampleRef="synthetic-qpc-$role";RecordRef=$baseline.SourceRef;Frequency=10000000L
            Raw=100L;Lower=99L;Upper=101L;ViewInstalled=$true;Line=$baseline.Line;Tick=$baseline.Tick;BodyId=$baseline.BodyId}
    }
}
$q.A.FirstOffer=@{Kind='PreOffer';DomainRef=$evidence.BaselineOrderRef;StreamRef=$q.A.StreamRef
    Process=$q.A.Process;Epoch=$q.A.Epoch;SampleRef='synthetic-preoffer';RecordRef='synthetic-A-offer'
    Frequency=10000000L;Raw=103L;Lower=102L;Upper=104L;Line=3L;Sequence=1L;WriterReturned=$true
    AfterTick=1024L;ConfirmedTick=1024L;TargetTick=1030L;Action='take';ScriptSha256=$plan.ClientA.Sha256}
$evidence.OriginalLines.A.FirstOffer=@{RecordRef='synthetic-A-offer';StreamRef=$q.A.StreamRef
    Process=$q.A.Process;Epoch=$q.A.Epoch;Line=3L;Sequence=1L;ConfirmedTick=1024L;TargetTick=1030L;Action='take'}
$evidence.QpcOrder=$q
$got=Compare-LiveContactDenialEncounter @inputs
if($got.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams' -or $got.Authority.Count -ne 52 -or
    $got.CausalEvidence.BBaselineBounds.Upper -ne 101 -or $got.CausalEvidence.FirstOfferBounds.Lower -ne 102 -or
    $got.Plan.ClientB.Bytes -or $got.CueProjection.GuestVerdict -cne 'Missing-Daybreak'){throw 'QPC synthetic joined projection differs'}
'PASS exact one-counter separation with unchanged authority and cue windows'
function Refuse-Qpc($name,$reason,[scriptblock]$mutate){
    $probe=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($inputs,30))
    $probe.Scripts[0].Bytes=[byte[]]$probe.Scripts[0].Bytes
    $card=$probe.Evidence.QpcOrder
    & $mutate
    $actual=try{$null=Compare-LiveContactDenialEncounter @probe;'accepted'}catch{$_.Exception.Message}
    if($actual -cne $reason){throw "$name unexpected outcome: $actual"}
    "PASS $name"
}
Refuse-Qpc boundary-equality 'Unavailable strict baseline-before-offer QPC separation.' {$card.B.Baseline.Raw=101L;$card.B.Baseline.Lower=100L;$card.B.Baseline.Upper=102L}
Refuse-Qpc reversed-A 'Unavailable strict baseline-before-offer QPC separation.' {$card.A.Baseline.Raw=105L;$card.A.Baseline.Lower=104L;$card.A.Baseline.Upper=106L}
Refuse-Qpc overlap 'Unavailable strict baseline-before-offer QPC separation.' {$card.B.Baseline.Raw=102L;$card.B.Baseline.Lower=101L;$card.B.Baseline.Upper=103L}
Refuse-Qpc overflow 'Unavailable valid signed QPC interval.' {$card.A.FirstOffer.Raw=[long]::MaxValue}
Refuse-Qpc mixed-frequency 'Unavailable bound presenter sample: PostBaseline' {$card.B.Baseline.Frequency=10000001L}
Refuse-Qpc different-boot 'Unavailable independently verified Windows QPC domain.' {$card.Domain.VerifiedSameBoot=$false}
Refuse-Qpc foreign-domain 'Unavailable bound presenter sample: PostBaseline' {$card.B.Baseline.DomainRef='different-boot'}
Refuse-Qpc stale-run 'Unavailable independently verified Windows QPC domain.' {$card.Domain.Run=83L}
Refuse-Qpc missing-slot 'Unavailable independent original slot verification.' {$probe.Evidence.Remove('SlotReviewRef')}
Refuse-Qpc swapped-slot 'Unavailable original slot or stream binding: B' {$card.B.Slot=1L}
Refuse-Qpc alias-origins 'Expected distinct retained original A and B streams.' {$card.B.StreamRef=$card.A.StreamRef;$probe.Evidence.OriginalLines.B.SourceRef=$card.A.StreamRef}
Refuse-Qpc wrong-role 'Unavailable original slot or stream binding: B' {$card.B.Participant='A:1'}
Refuse-Qpc lost-occurrence 'Unavailable complete original presenter evidence: B' {$card.B.Lost=1L}
Refuse-Qpc missing-sample 'Unavailable bound presenter sample: PostBaseline' {$card.B.Remove('Baseline')}
Refuse-Qpc tampered-interval 'Unavailable exact retained QPC bounds.' {$card.B.Baseline.Upper=100L}
Refuse-Qpc wrong-line 'Unavailable original baseline coordinates: B' {$card.B.Baseline.Line=3L}
Refuse-Qpc missing-handoff 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.Remove('WriterReturned')}
Refuse-Qpc same-producer-reversed 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.Line=1L}
Refuse-Qpc shifted-offer 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.ConfirmedTick=1025L}
Refuse-Qpc changed-script 'Expected exactly one matching A:1 script and passive B:1.' {$probe.Scripts[0].Bytes[0]=0}
Refuse-Qpc ordinal-only 'Expected one independent Windows QPC order witness.' {$probe.Evidence.Remove('QpcOrder');$probe.Evidence.CausalOrder=@{}}
Refuse-Qpc passive-B-input 'Unavailable original A first offer and passive B.' {$card.B.ObservedInputCount=1L}
Refuse-Qpc underflow 'Unavailable valid signed QPC interval.' {$card.A.Baseline.Raw=[long]::MinValue}
Refuse-Qpc inactive-A-baseline 'Unavailable original installed baseline view: A' {$card.A.Baseline.ViewInstalled=$false}
Refuse-Qpc missing-B-installation 'Unavailable original installed baseline view: B' {$card.B.Baseline.Remove('ViewInstalled')}
Refuse-Qpc false-B-installation 'Unavailable original installed baseline view: B' {$card.B.Baseline.ViewInstalled=$false}
Refuse-Qpc wrong-offer-eligibility 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.AfterTick=1023L}
Refuse-Qpc missing-offer-eligibility 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.Remove('AfterTick')}
Refuse-Qpc displaced-physical-confirmation 'Unavailable matching original physical A offer.' {$probe.Evidence.OriginalLines.A.FirstOffer.ConfirmedTick=1025L}
Refuse-Qpc displaced-physical-offer-line 'Unavailable matching original physical A offer.' {$probe.Evidence.OriginalLines.A.FirstOffer.Line=4L}
Refuse-Qpc missing-physical-offer 'Unavailable matching original physical A offer.' {$probe.Evidence.OriginalLines.A.Remove('FirstOffer')}
Refuse-Qpc zero-qpc 'Unavailable valid signed QPC interval.' {$card.A.Baseline.Raw=0L;$card.A.Baseline.Lower=-1L;$card.A.Baseline.Upper=1L}
Refuse-Qpc negative-qpc 'Unavailable valid signed QPC interval.' {$card.B.Baseline.Raw=-2L;$card.B.Baseline.Lower=-3L;$card.B.Baseline.Upper=-1L}
Refuse-Qpc domain-clock-array 'Unavailable independently verified Windows QPC domain.' {$card.Domain.Clock=@($card.Domain.Clock)}
Refuse-Qpc sample-domain-array 'Unavailable bound presenter sample: PostBaseline' {$card.B.Baseline.DomainRef=@($card.B.Baseline.DomainRef)}
Refuse-Qpc slot-review-ref-array 'Unavailable original slot or stream binding: B' {$card.B.SlotReviewRef=@($card.B.SlotReviewRef)}
Refuse-Qpc baseline-record-ref-array 'Unavailable original baseline coordinates: B' {$card.B.Baseline.RecordRef=@($card.B.Baseline.RecordRef)}
Refuse-Qpc offer-script-ref-array 'Unavailable original A first offer and passive B.' {$card.A.FirstOffer.ScriptSha256=@($card.A.FirstOffer.ScriptSha256)}
Refuse-Qpc physical-offer-ref-array 'Unavailable matching original physical A offer.' {$probe.Evidence.OriginalLines.A.FirstOffer.RecordRef=@($probe.Evidence.OriginalLines.A.FirstOffer.RecordRef)}
. "$PSScriptRoot/presenter-cases.ps1"
