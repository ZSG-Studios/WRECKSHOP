#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$bundle=New-TrialFinish $leg
$w=Read-SH29Witness $bundle
Assert-SH31RetainedFinish $bundle $w
"$leg retained finish matched"
