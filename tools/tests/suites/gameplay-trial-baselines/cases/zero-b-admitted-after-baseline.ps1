#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[2].tick=$T-49
try { Assert-SH32Baselines $b $plan; throw 'Accepted after' }
catch { if ($_.Exception.Message -cne 'B selected baseline') { throw }; $_.Exception.Message }
