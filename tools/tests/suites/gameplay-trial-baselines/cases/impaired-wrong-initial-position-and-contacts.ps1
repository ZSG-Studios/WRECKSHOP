#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$T=2000
$b=New-BaselinePair $T
$plan=@{Body=7}
$b.ClientB.Lines[1]=$b.ClientB.Lines[1].Replace('-100','100').Replace('contacts=0','contacts=1')
$b.AuthorityCapture[3].state.positionMm[0]=100
$b.AuthorityCapture[3].state.contacts=1
try { Assert-SH32Baselines $b $plan; throw 'Accepted fullState' }
catch { if ($_.Exception.Message -cne 'B selected baseline') { throw }; $_.Exception.Message }
