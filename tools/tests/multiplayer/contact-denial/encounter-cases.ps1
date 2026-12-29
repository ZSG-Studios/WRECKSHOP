$ErrorActionPreference='Stop'
. "$PSScriptRoot/encounter.ps1"
. "$PSScriptRoot/fixture/numeric-order.ps1"
. "$PSScriptRoot/fixture/interop.ps1" -PhysicalReader "$PSScriptRoot/physical-authority.ps1"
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
$f.Binding.Roles.B.BaselineTick=1024L
$f.Clients.B.Rows[0].tick=1024L
$baselines[1].Tick=1024L
$order=@{RunId='synthetic-81';SourceRef='synthetic-before-offer';ABaselineRef='synthetic-A';BBaselineRef='synthetic-B'
    OfferRef='synthetic-first-A-offer';OfferParticipant='A:1';OfferProcess=11L;OfferTick=1024L;OfferTarget=1030L
    OfferAction='take';ScriptSha256=$plan.ClientA.Sha256;ABaselineOrdinal=1L;BBaselineOrdinal=2L;OfferOrdinal=3L}
$evidence.OriginalLines=$f.OriginalLines
$evidence.CausalOrder=$order
$inputs=@{Anchor=$anchor;Baselines=$baselines;Scripts=$scripts;Binding=$f.Binding;Journal=$f.Journal;Clients=$f.Clients;Evidence=$evidence}
$outcome=Compare-ContactDenialNumericFixture @inputs
if($outcome.EvidenceRole -cne 'OfflineNumericFixture' -or $outcome.Authority.Count -ne 52 -or $outcome.Comparison.RestoredCueId -cne '51' -or
    $outcome.CueProjection.GuestVerdict -cne 'Missing-Daybreak' -or $outcome.Plan.ClientB.Bytes -or
    ([Text.Encoding]::ASCII.GetString($outcome.Plan.ClientA.Bytes).Split([char]10).Count-1) -ne 12){
    throw 'Combined public projection differs'
}
'PASS composed-original-contact-encounter'
function Refuse-Encounter($reason) {
    $actual=try{$null=Compare-ContactDenialNumericFixture @inputs;'accepted'}catch{$_.Exception.Message}
    if($actual -cne $reason){throw "Unexpected integrated result: $actual"}
}
$inputs.Evidence=$null
Refuse-Encounter 'Missing independent contact encounter evidence.'
'PASS composed-no-external-evidence'
$inputs.Evidence=$evidence
$evidence.Session=83L
Refuse-Encounter 'Contact encounter identity differs: Session'
'PASS composed-cross-session'
$evidence.Session=82L
$baselines[1].Epoch=8L
Refuse-Encounter 'Contact encounter baseline differs: B'
'PASS composed-cross-epoch-baseline'
$baselines[1].Epoch=2L
$originalBRows=$f.Clients.B.Rows
$f.Clients.B.Rows=@($f.Clients.B.Rows | Where-Object kind -CNE 'client_cue')
Refuse-Encounter 'Incomplete delivery'
'PASS composed-missing-original-B-cue'

$f.Clients.B.Rows = $originalBRows
$evidence.Remove('CausalOrder')
Refuse-Encounter 'Missing independent first-offer causal evidence.'
'PASS same-tick-baseline-without-causal-witness-refused'
$evidence.CausalOrder=$order
$order.BBaselineOrdinal=3L
Refuse-Encounter 'Both original baselines must be recorded before the first offer.'
'PASS causal-ordinal-equality-refused'
$order.BBaselineOrdinal=4L
Refuse-Encounter 'Both original baselines must be recorded before the first offer.'
'PASS late-original-baseline-refused'
$order.Remove('BBaselineOrdinal')
Refuse-Encounter 'Both original baselines must be recorded before the first offer.'
'PASS missing-original-baseline-ordinal-refused'
$order.BBaselineOrdinal=2L
$order.BBaselineRef='synthetic-A'
Refuse-Encounter 'Missing bound first-offer causal evidence.'
'PASS crossed-original-baseline-refused'
$order.BBaselineRef='synthetic-B'
$order.SourceRef='unrelated-order-source'
Refuse-Encounter 'First-offer causal source differs.'
'PASS unrelated-order-source-refused'

$order.SourceRef='synthetic-before-offer'
function Reset-EncounterOrdinals($Rows){
    for($i=0;$i -lt $Rows.Count;$i++){$Rows[$i].sequence=$i+1}
    $Rows
}
$probes=[ordered]@{
    'missing-host-stop'=@({$b.Journal.Rows[-1].kind='missing'},'Contact authority terminal Host row differs')
    'missing-footer'=@({$b.Journal.Remove('Footer')},'Contact authority journal is not complete')
    'missing-external-evidence'=@({$b.Remove('Evidence')},'Missing independent contact encounter evidence\.')
    'missing-coverage'=@({$b.Evidence.Remove('CueCoverageRef')},'Missing independent contact encounter evidence: CueCoverageRef')
    'wrong-begin'=@({$b.Evidence.RestoredBeginRef='authority:5'},'External verdicts do not bind distinct begins')
    'wrong-publication-peer'=@({$b.Journal.Rows[47].peer=21},'Expected one recipient publication')
    'wrong-client-process'=@({$b.Clients.B.Header.process=11},'Wrong original recipient')
    'missing-B-final'=@({$b.Clients.B.Rows=$b.Clients.B.Rows[0..2]},'Incomplete delivery')
    'displaced-103-block'=@({
        $v=$b.Journal.Rows
        $b.Journal.Rows=@(Reset-EncounterOrdinals ($v[0..43]+$v[48..55]+$v[44..47]+@($v[56])))
    },'Restored cue publication does not precede the \+103 lane commit')
    'shifted-B-baseline-line'=@({$b.Clients.B.Rows[0].line=3},'Original baseline line differs for B')
    'shifted-B-cue-line'=@({$b.Clients.B.Rows[1].line=7;$b.Clients.B.Rows[2].line=8},'Original cue line differs for B')
}
foreach($entry in $probes.GetEnumerator()){
    $b=[Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($inputs,30))
    $b.Scripts[0].Bytes=[byte[]]$b.Scripts[0].Bytes
    $b.Journal.Rows=@($b.Journal.Rows)
    foreach($row in $b.Journal.Rows){if($row.snapshot){$row.snapshot.positionMm=@($row.snapshot.positionMm)}}
    & $entry.Value[0]
    $reason=try{$null=Compare-ContactDenialNumericFixture @b;'accepted'}catch{$_.Exception.Message}
    if($reason -cnotmatch ('\A(?:'+$entry.Value[1]+')\.?\z')){
        throw "SH33 $($entry.Key) unexpected refusal: $reason"
    }
    "PASS SH33 $($entry.Key) => $reason"
}

$v=$inputs.Journal.Rows
$inputs.Journal.Rows=@(Reset-EncounterOrdinals ($v[0..45]+@($v[47],$v[46])+$v[48..56]))
$swapped=Compare-ContactDenialNumericFixture @inputs
if($swapped.CueProjection.Deliveries.A.PublishSequence -ne 48 -or $swapped.CueProjection.Deliveries.B.PublishSequence -ne 47){
    throw 'Recipient publication order was reassigned'
}
'PASS either genuine recipient publication order'
