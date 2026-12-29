#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[3].state.positionMm[0]=100
try { Assert-SH32Baselines $b $plan; throw 'Accepted position' }
catch { if ($_.Exception.Message -cne 'B baseline position') { throw }; $_.Exception.Message }
