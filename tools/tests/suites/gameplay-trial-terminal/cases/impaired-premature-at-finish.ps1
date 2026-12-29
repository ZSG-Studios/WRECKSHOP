#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$f=New-RP45Case $leg
$journal=$f.AuthorityCapture
$end=$journal[-3]
$end.finalTick=$f.SegmentAnchorTick+57
$commit=@($journal | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $end.finalTick })[0]
if (!$commit) { throw 'Fixture final commit missing' }
$ci=[array]::IndexOf($journal,$commit)
$ei=[array]::IndexOf($journal,$end)
$commit.sequence,$end.sequence=$end.sequence,$commit.sequence
$journal[$ci],$journal[$ei]=$end,$commit
$nativeFixture=New-RP35Fixture $leg
$nativeFixture.AuthorityCapture=$journal
$f.Projection=Read-RP21GameplayLeg @nativeFixture
Confirm-TrialFinishOrder $f $commit $end $leg 'premature'
