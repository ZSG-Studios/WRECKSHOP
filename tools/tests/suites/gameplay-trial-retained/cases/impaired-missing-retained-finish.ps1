#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$bundle=New-TrialFinish $leg
$w=Read-SH29Witness $bundle
$bundle.Launcher.Remove('observedFinish')
$reason=try {Assert-SH31RetainedFinish $bundle $w; 'accepted'} catch {$_.Exception.Message}
if ($reason -cne 'Missing reviewed launcher observedFinish') {throw $reason}
$reason
