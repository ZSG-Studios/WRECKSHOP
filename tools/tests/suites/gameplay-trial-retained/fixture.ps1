function New-TrialFinish([string]$leg) {
    $t=if ($leg -ceq 'zero') {1000L} else {2000L}
    $mode=if ($leg -ceq 'zero') {'GameplayZero'} else {'GameplayImpaired'}
    $final=$t+57
    $bundle=@{Leg=$leg;SegmentAnchorTick=$t;AuthorityCapture=@(
        @{kind='authorityCapture';schemaVersion=1;runId=100L;sessionId=100L;process=201L}
        @{kind='laneCommit';tick=$final;sequence=1;snapshotStatus='observed';snapshot=@{tick=$final}}
        @{kind='gameplayTrialEnd';leg=$leg;tick=$final;finalTick=$final;sequence=2;result='finished'}
    );Launcher=@{observedFinish=@{Kind='gameplayTrialEnd';Run=100;Session=100;HostProcess=201
        Mode=$mode;Leg=$leg;Tick=$final;FinalTick=$final;SourceSequence=2;LaneCommitSequence=1;Result='finished';AuthorityClosed=$false}}}
    $bundle
}
