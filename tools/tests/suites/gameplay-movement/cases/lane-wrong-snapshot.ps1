param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$checkpoints = (Get-LiveLaneLimitPlan 3000).Checkpoints
$checkpoint=$checkpoints[5]
$direction = if ($checkpoint.Action -ceq 'left') { -1 } else { 1 }
$commit = @{requestId=9; committedDirection=$direction; beforeXMm=$checkpoint.Before; afterXMm=$checkpoint.After
    began=$false; snapshotStatus='observed'; snapshot=@{positionMm=@($checkpoint.After,0,0)}}
Assert-MovementRefusal @{id='lane-wrong-snapshot';reason='authority commit differs at positive-recovery';read={
        $bad = $commit.Clone(); $bad.snapshot=@{positionMm=@(9000,0,0)}
        Assert-LiveLaneLimitCommit $bad $checkpoints[5]
    }}
'lane-wrong-snapshot'
