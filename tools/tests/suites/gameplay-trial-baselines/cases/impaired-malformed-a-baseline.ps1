#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.ClientA.Lines[1]=$b.ClientA.Lines[1].Replace('true','1')
try { Assert-SH32Baselines $b $plan; throw 'Accepted malformed' }
catch { if ($_.Exception.Message -cne 'Malformed client snapshot') { throw }; $_.Exception.Message }
