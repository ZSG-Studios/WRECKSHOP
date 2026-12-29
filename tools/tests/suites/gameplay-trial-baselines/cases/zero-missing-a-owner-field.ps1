#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[1].state.Remove('owner')
try { Assert-SH32Baselines $b $plan; throw 'Accepted owner' }
catch { if ($_.Exception.Message -cne 'A baseline state') { throw }; $_.Exception.Message }
