#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.ClientA.Lines[-2]=$f.ClientA.Lines[-2].Replace('not_appended','appended');$f.ClientA.Lines[-1]=$f.ClientA.Lines[-1].Replace('not_appended=1','not_appended=0')
$expected='unavailable: Local append lacks its independent raw observation'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "no delivery observation expected [$($expected)], got [$actual]"}
"no delivery observation => $actual"
