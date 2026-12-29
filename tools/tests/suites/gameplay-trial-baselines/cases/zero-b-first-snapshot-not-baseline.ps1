#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.ClientB.Lines[1]=$b.ClientB.Lines[1].Replace('true','false')
try { Assert-SH32Baselines $b $plan; throw 'Accepted flag' }
catch { if ($_.Exception.Message -cne 'Missing first client baseline') { throw }; $_.Exception.Message }
