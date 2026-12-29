#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.Launcher.Baselines.B.Phase.epoch=4
try { Assert-SH32Baselines $b $plan; throw 'Accepted wrongEpoch' }
catch { if ($_.Exception.Message -cne 'B phase epoch') { throw }; $_.Exception.Message }
