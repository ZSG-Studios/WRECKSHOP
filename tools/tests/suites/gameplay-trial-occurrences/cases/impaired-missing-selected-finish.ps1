#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.Witness.Remove('HostFinish')
$expected='unavailable: Missing selected terminal or local occurrence evidence'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "missing selected finish expected [$($expected)], got [$actual]"}
"missing selected finish => $actual"
