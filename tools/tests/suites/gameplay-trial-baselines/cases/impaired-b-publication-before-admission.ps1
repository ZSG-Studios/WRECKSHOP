#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[3].sequence=2
try { Assert-SH32Baselines $b $plan; throw 'Accepted order' }
catch { if ($_.Exception.Message -cne 'B baseline state') { throw }; $_.Exception.Message }
