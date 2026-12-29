#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.Launcher.Baselines.B.Phase.line=1
try { Assert-SH32Baselines $b $plan; throw 'Accepted swapped' }
catch { if ($_.Exception.Message -cne 'B phase line') { throw }; $_.Exception.Message }
