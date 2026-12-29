#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.SegmentAnchorTick=$T-23
try { Assert-SH32Baselines $b $plan; throw 'Accepted deadline' }
catch { if ($_.Exception.Message -cne 'A selected baseline') { throw }; $_.Exception.Message }
