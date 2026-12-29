#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
. "$PSScriptRoot/encounter.ps1"
. "$PSScriptRoot/fixture/numeric-order.ps1"
. "$PSScriptRoot/fixture/interop.ps1"

function New-ContactNumericFixture {
    $f=New-ContactPhysicalFixture
    foreach($key in 'Run','Session','HostProcess','AnchorTick','BodyId'){ $f.Binding[$key]=[long]$f.Binding[$key] }
    $anchor=@{RunId='synthetic-81';HostObservationRef='synthetic-host';ObservedTick=690L;AnchorTick=1000L}
    $baselines = foreach($role in 'A','B'){
        $identity=$f.Binding.Roles[$role]
        foreach($key in 'Process','BaselineTick','Epoch'){ $identity[$key]=[long]$identity[$key] }
        @{Participant="${role}:1";RunId='synthetic-81';Original=$true;Eligible=$true;Tick=$identity.BaselineTick
          BodyId='17';SourceRef="synthetic-$role";Process=$identity.Process;Epoch=$identity.Epoch;Line=2L}
        $f.OriginalLines[$role].BaselineRef="synthetic-$role"
    }
    $plan=New-LiveContactDenialInputPlan $anchor
    $scripts=@(@{Participant='A:1';Sha256=$plan.ClientA.Sha256;Bytes=$plan.ClientA.Bytes})
    $evidence=@{RunId='synthetic-81';HostObservationRef='synthetic-host';Run=81L;Session=82L;HostProcess=9L;AnchorTick=1000L;BodyId=17L
        DeniedReadRef='synthetic-denial';RestoredReadRef='synthetic-restoration';DeniedBeginRef='authority:5';RestoredBeginRef='authority:44'
        CueCoverageRef='synthetic-coverage';BaselineOrderRef='synthetic-before-offer'}
    $f.Binding.Roles.A.BaselineTick=695L
    $f.Clients.A.Rows[0].tick=695L
    $baselines[0].Tick=695L
    $f.Binding.Roles.B.BaselineTick=1024L
    $f.Clients.B.Rows[0].tick=1024L
    $baselines[1].Tick=1024L
    $order=@{RunId='synthetic-81';SourceRef='synthetic-before-offer';ABaselineRef='synthetic-A';BBaselineRef='synthetic-B'
        OfferRef='synthetic-first-A-offer';OfferParticipant='A:1';OfferProcess=11L;OfferTick=1024L;OfferTarget=1030L
        OfferAction='take';ScriptSha256=$plan.ClientA.Sha256;ABaselineOrdinal=1L;BBaselineOrdinal=2L;OfferOrdinal=3L}
    $evidence.OriginalLines=$f.OriginalLines
    $evidence.CausalOrder=$order
    @{Anchor=$anchor;Baselines=$baselines;Scripts=$scripts;Binding=$f.Binding;Journal=$f.Journal;Clients=$f.Clients;Evidence=$evidence}
}

function Reset-EncounterOrdinals($Rows){
    for($i=0;$i -lt $Rows.Count;$i++){$Rows[$i].sequence=$i+1}
    $Rows
}

function Assert-ContactEncounterRefusal($Name, $Reason, [scriptblock]$Change) {
    $encounter=New-ContactNumericFixture
    $b=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($encounter,30))
    $b.Scripts[0].Bytes=[byte[]]$b.Scripts[0].Bytes
    $b.Journal.Rows=@($b.Journal.Rows)
    foreach ($row in $b.Journal.Rows) { if ($row.snapshot) { $row.snapshot.positionMm=@($row.snapshot.positionMm) } }
    & $Change
    $actual=try { $null=Compare-ContactDenialNumericFixture @b; 'accepted' } catch { $_.Exception.Message }
    if ($actual -cnotmatch ('\A(?:'+$Reason+')\.?\z')) { throw "SH33 $Name unexpected refusal: $actual" }
    "PASS SH33 $Name => $actual"
}
