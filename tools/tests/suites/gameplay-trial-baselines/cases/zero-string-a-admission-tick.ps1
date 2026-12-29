#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[0].tick='189'
try { Assert-SH32Baselines $b $plan; throw 'Accepted string' }
catch { if ($_.Exception.Message -cne 'A admission tick') { throw }; $_.Exception.Message }
