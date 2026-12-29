#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
. "$PSScriptRoot/encounter-cases.ps1"

function New-ContactQpcFixture {
    $encounter=New-ContactNumericFixture
    $anchor=$encounter.Anchor
    $evidence=$encounter.Evidence
    $baselines=$encounter.Baselines
    $plan=New-LiveContactDenialInputPlan $anchor
    # Use the B-first publication order independently of any previous case.
    $v=$encounter.Journal.Rows
    $encounter.Journal.Rows=@(Reset-EncounterOrdinals ($v[0..45]+@($v[47],$v[46])+$v[48..56]))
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
            Player=[long]$encounter.Binding.Roles[$role].Player;Participant=$baseline.Participant
            Process=$baseline.Process;Epoch=$baseline.Epoch;StreamRef=$encounter.Evidence.OriginalLines[$role].SourceRef
            Complete=$true;Lost=0L;ObservedInputCount=0L;AdditionalBaselines=0L;FirstOfferCount=(2L-$slot)
            Baseline=@{Kind='PostBaseline';DomainRef=$evidence.BaselineOrderRef
                StreamRef=$encounter.Evidence.OriginalLines[$role].SourceRef;Process=$baseline.Process;Epoch=$baseline.Epoch
                SampleRef="synthetic-qpc-$role";RecordRef=$baseline.SourceRef;Frequency=10000000L
                Raw=100L;Lower=99L;Upper=101L;ViewInstalled=$true;Line=$baseline.Line;Tick=$baseline.Tick;BodyId=$baseline.BodyId}
        }
    }
    $q.A.ObservedInputCount=12L
    # Leave space for every input and the earlier confirmations in the A source.
    $encounter.Clients.A.Rows[1].line=510L
    $encounter.Clients.A.Rows[2].line=511L
    $encounter.Clients.A.Rows[3].line=525L
    $encounter.Evidence.OriginalLines.A.CueLine=511L
    $q.A.FirstOffer=@{Kind='PreOffer';DomainRef=$evidence.BaselineOrderRef;StreamRef=$q.A.StreamRef
        Process=$q.A.Process;Epoch=$q.A.Epoch;SampleRef='synthetic-preoffer';RecordRef='synthetic-A-offer'
        Frequency=10000000L;Raw=103L;Lower=102L;Upper=104L;Line=400L;Sequence=1L;WriterReturned=$true
        AfterTick=1024L;ConfirmedTick=1024L;TargetTick=1030L;Action='take';ScriptSha256=$plan.ClientA.Sha256}
    $evidence.OriginalLines.A.FirstOffer=@{RecordRef='synthetic-A-offer';StreamRef=$q.A.StreamRef
        Process=$q.A.Process;Epoch=$q.A.Epoch;Line=400L;Sequence=1L;ConfirmedTick=1024L;TargetTick=1030L;Action='take'}
    $evidence.QpcOrder=$q
    $encounter
}

function Refuse-Qpc($name,$reason,[scriptblock]$mutate){
    $probe=New-ContactQpcFixture
    $probe.Scripts[0].Bytes=[byte[]]$probe.Scripts[0].Bytes
    $card=$probe.Evidence.QpcOrder
    & $mutate
    $actual=try{$null=Compare-LiveContactDenialEncounter @probe;'accepted'}catch{$_.Exception.Message}
    if($actual -cne $reason){throw "$name unexpected outcome: $actual"}
    "PASS $name"
}
