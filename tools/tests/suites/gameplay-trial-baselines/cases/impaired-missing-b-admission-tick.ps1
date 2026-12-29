#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[2].Remove('tick')
try { Assert-SH32Baselines $b $plan; throw 'Accepted absent' }
catch { if ($_.Exception.Message -cne 'B admission tick') { throw }; $_.Exception.Message }
