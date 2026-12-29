#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.ClientB.Lines=@($b.ClientB.Lines | ForEach-Object { $_.Replace("tick=$($T-50) ","tick=$($T-27) ") })
$b.Launcher.Baselines.B.Phase.tick=$T-27
$b.AuthorityCapture[3].tick=$T-27
try { Assert-SH32Baselines $b $plan; throw 'Accepted lateB' }
catch { if ($_.Exception.Message -cne 'B selected baseline') { throw }; $_.Exception.Message }
