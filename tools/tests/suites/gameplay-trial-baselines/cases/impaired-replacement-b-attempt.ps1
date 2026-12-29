#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.Launcher.Baselines.B.Record.attempt=2
try { Assert-SH32Baselines $b $plan; throw 'Accepted replacement' }
catch { if ($_.Exception.Message -cne 'B registration attempt') { throw }; $_.Exception.Message }
