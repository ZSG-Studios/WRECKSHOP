#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.Launcher.Baselines.A.Header.process=84
try { Assert-SH32Baselines $b $plan; throw 'Accepted process' }
catch { if ($_.Exception.Message -cne 'A checkpoint process') { throw }; $_.Exception.Message }
