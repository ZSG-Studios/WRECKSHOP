#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$fixture=New-RP45Case $leg
$terminal=$fixture.AuthorityCapture[-3]
$terminal.finalTick=$fixture.SegmentAnchorTick+57
$result=Invoke-RP46Joint $fixture
if ($result.Status -cne 'proved') { throw "SV55 public shape did not join on $leg" }
"$leg actual-format synthetic joint: $($result.Status)"
