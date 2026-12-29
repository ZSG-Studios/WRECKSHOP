#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=1000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.AuthorityCapture[0].kind='none'
try { Assert-SH32Baselines $b $plan; throw 'Accepted missing' }
catch { if ($_.Exception.Message -cne 'A missing or duplicate admission') { throw }; $_.Exception.Message }
