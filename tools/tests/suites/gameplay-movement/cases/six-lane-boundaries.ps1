param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$checkpoints = (Get-LiveLaneLimitPlan 3000).Checkpoints
if ($checkpoints.Count -ne 6) { throw 'Expected six boundary checks' }
foreach ($checkpoint in $checkpoints) {
    $direction = if ($checkpoint.Action -ceq 'left') { -1 } else { 1 }
    $commit = @{requestId=9; committedDirection=$direction; beforeXMm=$checkpoint.Before; afterXMm=$checkpoint.After
        began=$false; snapshotStatus='observed'; snapshot=@{positionMm=@($checkpoint.After,0,0)}}
    Assert-LiveLaneLimitCommit $commit $checkpoint
}
'six-lane-boundaries'
