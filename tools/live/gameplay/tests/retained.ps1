$ErrorActionPreference='Stop'
. "$PSScriptRoot/../readers.ps1"
foreach ($leg in 'zero','impaired') {
    $t=if ($leg -ceq 'zero') {1000L} else {2000L}
    $mode=if ($leg -ceq 'zero') {'GameplayZero'} else {'GameplayImpaired'}
    $final=$t+57
    $bundle=@{Leg=$leg;SegmentAnchorTick=$t;AuthorityCapture=@(
        @{kind='authorityCapture';schemaVersion=1;runId=100L;sessionId=100L;process=201L}
        @{kind='laneCommit';tick=$final;sequence=1;snapshotStatus='observed';snapshot=@{tick=$final}}
        @{kind='gameplayTrialEnd';leg=$leg;tick=$final;finalTick=$final;sequence=2;result='finished'}
    );Launcher=@{observedFinish=@{Kind='gameplayTrialEnd';Run=100;Session=100;HostProcess=201
        Mode=$mode;Leg=$leg;Tick=$final;FinalTick=$final;SourceSequence=2;LaneCommitSequence=1;Result='finished';AuthorityClosed=$false}}}
    $w=Read-SH29Witness $bundle
    Assert-SH31RetainedFinish $bundle $w
    "$leg retained finish matched"
    foreach ($key in 'Kind','Run','Session','HostProcess','Mode','Leg','Tick','FinalTick','SourceSequence','LaneCommitSequence','Result') {
        $record=$bundle.Launcher.observedFinish
        $original=$record[$key]
        $record[$key]=if ($original -is [string]) {'other'} else {$original+1}
        $reason=try {Assert-SH31RetainedFinish $bundle $w; 'accepted'} catch {$_.Exception.Message}
        if ($reason -cne "Selected finish differs in $key") {throw "$leg $key $reason"}
        $record[$key]=$original
    }
    $bundle.Launcher.Remove('observedFinish')
    $reason=try {Assert-SH31RetainedFinish $bundle $w; 'accepted'} catch {$_.Exception.Message}
    if ($reason -cne 'Missing reviewed launcher observedFinish') {throw $reason}
    "$leg 12 retained finish refusals"
}
