#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[2].tick=$T-4
try { Assert-SH32Baselines $b $plan; throw 'Accepted late' }
catch { if ($_.Exception.Message -cne 'B admission tick') { throw }; $_.Exception.Message }
