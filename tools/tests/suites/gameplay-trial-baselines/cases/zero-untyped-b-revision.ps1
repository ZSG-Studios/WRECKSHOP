#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[3].state.revision='1'
try { Assert-SH32Baselines $b $plan; throw 'Accepted wrongState' }
catch { if ($_.Exception.Message -cne 'B baseline state') { throw }; $_.Exception.Message }
