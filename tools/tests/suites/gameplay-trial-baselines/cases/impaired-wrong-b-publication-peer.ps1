#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[3].peer=91
try { Assert-SH32Baselines $b $plan; throw 'Accepted unpublished' }
catch { if ($_.Exception.Message -cne 'B baseline publication count') { throw }; $_.Exception.Message }
