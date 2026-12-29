#Requires -Version 7.2
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../readers.ps1"
function New-BaselinePair($T) {
    $b=@{SegmentAnchorTick=$T;Launcher=@{Baselines=@{}};OriginalLogs=@{};AuthorityCapture=@()}
    foreach ($role in 'A','B') {
        if ($role -ceq 'A') {
            $epoch=4;$player=31;$peer=91;$process=83;$tick=$T-810;$owner=$null;$name='None';$seq=1;$rev=0
        } else {
            $epoch=5;$player=32;$peer=92;$process=84;$tick=$T-50;$owner=31;$name='Some(31)';$seq=3;$rev=1
        }
        $log="$role.log"
        $b.OriginalLogs[$role]=$log
        $b["Client$role"]=@{Run=171;Session=172;Process=$process;Player=$player;Peer=$peer;Epoch=$epoch;Lines=@(
            'before'
            "client_observation local_us=1 epoch=$epoch tick=$tick body_id=7 position_mm=[-100, 0, 0] owner=$name revision=$rev contacts=0 baseline=true"
            "client_view phase=movement local_us=2 epoch=$epoch tick=$tick body_id=7"
        )}
        $b.Launcher.Baselines[$role]=@{
            Record=@{role=$role;attempt=1;identity=$process;log=$log;baselineEpoch=$epoch}
            Header=@{kind='capture';schemaVersion=1;role='client';runId=171;sessionId=172;process=$process}
            Phase=@{role=$role;attempt=1;process=$process;log=$log;line=2;tick=$tick;epoch=$epoch;signal="supplemental-$($role.ToLowerInvariant())-baseline"}
        }
        $b.AuthorityCapture+=@(
            @{kind='admittedPeer';sequence=$seq;epoch=$epoch;peer=$peer;player=$player;tick=$tick-1}
            @{kind='publishState';sequence=$seq+1;epoch=$epoch;peer=$peer;tick=$tick;state=@{bodyId=7;owner=$owner;contacts=0;positionMm=@(-100,0,0);revision=$rev}}
        )
    }
    $b
}
$cases=[ordered]@{
    malformed=@({$b.ClientA.Lines[1]=$b.ClientA.Lines[1].Replace('true','1')},'Malformed client snapshot')
    lateB=@({
        $b.ClientB.Lines=@($b.ClientB.Lines | ForEach-Object { $_.Replace("tick=$($T-50) ","tick=$($T-27) ") })
        $b.Launcher.Baselines.B.Phase.tick=$T-27
        $b.AuthorityCapture[3].tick=$T-27
    },'B selected baseline')
    fullState=@({
        $b.ClientB.Lines[1]=$b.ClientB.Lines[1].Replace('-100','100').Replace('contacts=0','contacts=1')
        $b.AuthorityCapture[3].state.positionMm[0]=100
        $b.AuthorityCapture[3].state.contacts=1
    },'B selected baseline')
    noRecord=@({$b.Launcher.Baselines.B.Remove('Record')},'Missing B registration')
    absent=@({$b.AuthorityCapture[2].Remove('tick')},'B admission tick')
    string=@({$b.AuthorityCapture[0].tick='189'},'A admission tick')
    late=@({$b.AuthorityCapture[2].tick=$T-4},'B admission tick')
    missing=@({$b.AuthorityCapture[0].kind='none'},'A missing or duplicate admission')
    flag=@({$b.ClientB.Lines[1]=$b.ClientB.Lines[1].Replace('true','false')},'Missing first client baseline')
    missed=@({$b.ClientA.Lines=@('before')},'Missing client snapshots')
    swapped=@({$b.Launcher.Baselines.B.Phase.line=1},'B phase line')
    replacement=@({$b.Launcher.Baselines.B.Record.attempt=2},'B registration attempt')
    process=@({$b.Launcher.Baselines.A.Header.process=84},'A checkpoint process')
    full=@({$b.Launcher.Baselines.B.Phase.signal='b-first-join'},'B phase signal')
    wrongBody=@({$plan.Body=8},'A selected baseline')
    wrongEpoch=@({$b.Launcher.Baselines.B.Phase.epoch=4},'B phase epoch')
    after=@({$b.AuthorityCapture[2].tick=$T-49},'B selected baseline')
    deadline=@({$b.SegmentAnchorTick=$T-23},'A selected baseline')
    unpublished=@({$b.AuthorityCapture[3].peer=91},'B baseline publication count')
    wrongState=@({$b.AuthorityCapture[3].state.revision='1'},'B baseline state')
    position=@({$b.AuthorityCapture[3].state.positionMm[0]=100},'B baseline position')
    owner=@({$b.AuthorityCapture[1].state.Remove('owner')},'A baseline state')
    order=@({$b.AuthorityCapture[3].sequence=2},'B baseline state')
}
foreach ($T in 1000,2000) {
    Assert-SH32Baselines (New-BaselinePair $T) @{Body=7}
    foreach ($item in $cases.GetEnumerator()) {
        $b=New-BaselinePair $T
        $plan=@{Body=7}
        & $item.Value[0]
        try { Assert-SH32Baselines $b $plan; throw "Accepted $($item.Key)" }
        catch { if ($_.Exception.Message -cne $item.Value[1]) { throw } }
    }
    "Baseline T=$T original pair and $($cases.Count) exact refusals passed"
}
