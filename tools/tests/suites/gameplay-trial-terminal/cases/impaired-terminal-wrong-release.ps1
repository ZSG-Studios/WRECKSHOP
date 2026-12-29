#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$case='wrong-release'
$pair=New-TrialTerminalCapture $case $Inputs.CaseDirectory
$paths=$pair.Paths
$pins=$pair.Pins
$expectedReason='Trial row lost its actual source formation or occurrence'
$reason=try{$null=Invoke-EV47GameplayComparison -Paths $paths -ReviewedSha256 $pins;'accepted'}catch{$_.Exception.Message}
if($reason -cne $expectedReason){throw "Native terminal $case unexpected result: $reason"}
"PASS native terminal $case refused: $reason"
