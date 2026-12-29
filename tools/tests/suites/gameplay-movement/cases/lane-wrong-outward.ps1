param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$checkpoints = (Get-LiveLaneLimitPlan 3000).Checkpoints
Assert-MovementRefusal @{id='lane-wrong-outward';reason='authority commit differs at negative-outward';read={
        Assert-LiveLaneLimitCommit @{requestId=1; committedDirection=1; beforeXMm=-9000; afterXMm=-9000
            began=$false; snapshotStatus='observed'; snapshot=@{positionMm=@(-9000,0,0)}} $checkpoints[1]
    }}
'lane-wrong-outward'
