#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.ClientA.Lines[-3]=$f.ClientA.Lines[-3].Replace('result=appended','result=not_appended');$f.ClientA.Lines[-1]=$f.ClientA.Lines[-1].Replace('not_appended=1','not_appended=2')
$expected='Observed raw occurrence differs from local append'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "raw from known failed append expected [$($expected)], got [$actual]"}
"raw from known failed append => $actual"
