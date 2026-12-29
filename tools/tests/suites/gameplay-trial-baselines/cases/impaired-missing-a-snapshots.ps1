#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.ClientA.Lines=@('before')
try { Assert-SH32Baselines $b $plan; throw 'Accepted missed' }
catch { if ($_.Exception.Message -cne 'Missing client snapshots') { throw }; $_.Exception.Message }
