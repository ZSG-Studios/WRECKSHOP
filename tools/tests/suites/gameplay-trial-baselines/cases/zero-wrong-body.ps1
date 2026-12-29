#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$plan.Body=8
try { Assert-SH32Baselines $b $plan; throw 'Accepted wrongBody' }
catch { if ($_.Exception.Message -cne 'A selected baseline') { throw }; $_.Exception.Message }
