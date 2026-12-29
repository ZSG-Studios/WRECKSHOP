#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.Launcher.Baselines.B.Remove('Record')
try { Assert-SH32Baselines $b $plan; throw 'Accepted noRecord' }
catch { if ($_.Exception.Message -cne 'Missing B registration') { throw }; $_.Exception.Message }
