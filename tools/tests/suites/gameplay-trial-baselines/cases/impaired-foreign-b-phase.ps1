#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.Launcher.Baselines.B.Phase.signal='b-first-join'
try { Assert-SH32Baselines $b $plan; throw 'Accepted full' }
catch { if ($_.Exception.Message -cne 'B phase signal') { throw }; $_.Exception.Message }
