#Requires -Version 7.2
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../cues.ps1"
function New-CueSample {
    $binding=@{Run=81;Session=82;HostProcess=9;BodyId=17;AnchorTick=1000L;Role='A:1';Player=71;Roles=@{}}
    $clients=@{}
    $auth=@(1059..1110|ForEach-Object {@{Tick=[long]$_;BodyId='17';Edge='none'}})
    $rows=@()
    foreach ($offset in 63,102) {
        $ordinal=$rows.Count+1
        $auth[$offset-59].Edge='begin'
        $auth[$offset-59].EdgeRef="authority:$ordinal"
        $rows+=@{sequence=$ordinal;kind='laneCommit';tick=1000+$offset;began=$true;snapshot=@{bodyId=17}}
    }
    $rows+=@{kind='validatedWorkerReply';tick=1103;sequence=3;contactAck=$true;contact=@{cueId=51;beginTick=1102;bodyId=17}}
    $rows+=@{kind='committedCue';tick=1103;id=51;sequence=4}
    foreach ($role in 'A','B') {
        $i=if($role -eq 'A'){1}else{2}
        $binding.Roles[$role]=@{Role=$role;Attempt=1;Process=10+$i;Peer=20+$i;Player=70+$i;Epoch=$i;BaselineTick=690}
        $rows+=@{kind='publishCue';tick=1103;sequence=4+$i;id=51;peer=20+$i;epoch=$i}
        $clients[$role]=@{Header=@{kind='capture';schemaVersion=1;role='client';process=10+$i;runId=81;sessionId=82};Rows=@(
            @{kind='client_observation';epoch=$i;line=2;tick=690;bodyId='17';baseline=$true}
            @{kind='client_observation';epoch=$i;line=8;tick=1103;bodyId='17';baseline=$false}
            @{kind='client_cue';epoch=$i;line=9;tick=1103;id='51'}
            @{kind='client_observation';epoch=$i;line=10;tick=1110;bodyId='17';baseline=$false}
        )}
    }
    $rows+=@{kind='laneCommit';tick=1103;sequence=7}
    $lines=@{}
    foreach($role in 'A','B'){
        $who=$binding.Roles[$role]
        $lines[$role]=@{Process=[long]$who.Process;Epoch=[long]$who.Epoch;SourceRef="synthetic-$role-lines";BaselineLine=2L;CueLine=9L}
    }
    @{OriginalLines=$lines;Binding=$binding;Journal=@{Header=@{kind='authorityCapture';schemaVersion=1;runId=81;sessionId=82;process=9};Rows=$rows};Authority=$auth;Clients=$clients}
}
$f=New-CueSample
$r=Read-ContactCueProjection @f
if (($r.Cues.Role -join ',') -cne 'Host,A:1,B:1' -or ($r.Cues.SourceRef -join ',') -cne 'authority:4,A:1:11:9,B:1:12:9' -or
    $r.GuestVerdict -cne 'Missing-Daybreak' -or $r.Contains('Evidence')) { throw 'Wrong result scope' }
foreach ($c in $r.Cues) {
    if ($c.Count -ne 6 -or $c.Id -cne '51' -or $c.CommittedTick -isnot [long] -or $c.CommittedTick -ne 1103 -or
        $c.BeginRef -cne 'authority:2' -or $c.BodyId -cne '17') { throw 'Wrong cue fields' }
}
'PASS restored three-row projection'
$vectors=@(
    ,@('missing',{$b.Rows=$b.Rows[0,1,3]},'Incomplete delivery')
    ,@('duplicate',{$b.Rows+=@{kind='client_cue';epoch=2;line=11;tick=1103;id='51'}},'Duplicate delivery')
    ,@('late',{$b.Rows[1].tick=1111},'Outside confirmation window')
    ,@('early',{$b.Rows[1].tick=1102},'Outside confirmation window')
    ,@('wrong-id',{$b.Rows[2].id='52'},'Wrong delivery')
    ,@('wrong-tick',{$b.Rows[2].tick=1104},'Wrong delivery')
    ,@('old-begin',{$rows[2].contact.beginTick=1063},'Wrong restored event')
    ,@('wrong-body',{$rows[2].contact.bodyId=7},'Wrong restored event')
    ,@('wrong-ref',{$f.Authority[43].EdgeRef='authority:1'},'Wrong physical attribution')
    ,@('replacement',{$f.Binding.Roles.B.Attempt=2},'Wrong original recipient')
    ,@('foreign',{$b.Header.process=11},'Wrong original recipient')
    ,@('alias',{$f.Binding.Roles.B.Player=71},'Aliased originals')
    ,@('epoch',{$b.Rows[2].epoch=1},'Recipient order or epoch')
    ,@('wrong-publication',{$rows[5].id=52},'Wrong publication')
    ,@('missing-publication',{$rows[6].sequence=6;$f.Journal.Rows=$rows[0..4]+@($rows[6])},'Expected two publications')
    ,@('duplicate-host',{$f.Journal.Rows+=@{sequence=8;kind='committedCue';tick=1103;id=51}},'Expected one Host cue')
    ,@('unlinked',{$rows[2].contact=$null},'Expected one Host contact')
    ,@('string-id',{$rows[3].id='51'},'Invalid cue integer')
)
foreach($v in $vectors){
    $f=New-CueSample;$b=$f.Clients.B;$rows=$f.Journal.Rows
    & $v[1]
    $reason=try{$null=Read-ContactCueProjection @f;''}catch{$_.Exception.Message}
    if ($reason -cne $v[2]) {throw "$($v[0]) unexpected: $reason"}
    "PASS $($v[0])"
}
'PASS 1 positive and 18 refusals'
