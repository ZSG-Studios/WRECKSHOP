#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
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

function Assert-ContactCueRefusal($Name, $Reason, [scriptblock]$Change) {
    $f=New-CueSample
    $b=$f.Clients.B
    $rows=$f.Journal.Rows
    & $Change
    $actual=try { $null=Read-ContactCueProjection @f; 'accepted' } catch { $_.Exception.Message }
    if ($actual -cne $Reason) { throw "$Name unexpected: $actual" }
    "PASS $Name"
}
