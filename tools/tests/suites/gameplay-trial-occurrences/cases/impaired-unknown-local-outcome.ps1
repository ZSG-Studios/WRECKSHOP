#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.ClientA.Lines[-3]=$f.ClientA.Lines[-3].Replace('completion_ordinal=Some(6) result=appended','completion_ordinal=None result=unknown')
$expected='unavailable: Local append outcome unresolved'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "unknown local outcome expected [$($expected)], got [$actual]"}
"unknown local outcome => $actual"
