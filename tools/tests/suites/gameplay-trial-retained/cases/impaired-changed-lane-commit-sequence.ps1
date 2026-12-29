#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$bundle=New-TrialFinish $leg
$w=Read-SH29Witness $bundle
$key='LaneCommitSequence'
$record=$bundle.Launcher.observedFinish
$original=$record[$key]
$record[$key]=if ($original -is [string]) {'other'} else {$original+1}
$reason=try {Assert-SH31RetainedFinish $bundle $w; 'accepted'} catch {$_.Exception.Message}
if ($reason -cne "Selected finish differs in $key") {throw "$leg $key $reason"}
$reason
