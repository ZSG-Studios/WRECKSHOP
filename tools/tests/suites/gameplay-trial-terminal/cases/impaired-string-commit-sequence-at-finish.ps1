#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$f=New-RP45Case $leg
$journal=$f.AuthorityCapture
$end=$journal[-3]
$end.finalTick=$f.SegmentAnchorTick+57
$commit=@($journal | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $end.finalTick })[0]
if (!$commit) { throw 'Fixture final commit missing' }
$commit.sequence=[string]$commit.sequence
Confirm-TrialFinishOrder $f $commit $end $leg 'string commit sequence'
