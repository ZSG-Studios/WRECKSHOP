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
