#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.ClientA.Lines[-1]=$f.ClientA.Lines[-1].Replace('pending=0','pending=1')
$expected='unavailable: Local app, capture or occurrence accounting incomplete'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "pending completion expected [$($expected)], got [$actual]"}
"pending completion => $actual"
