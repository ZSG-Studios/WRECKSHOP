#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.Witness.HostFinish.SourceSequence++
$expected='unavailable: No original selected Host finish row'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "ordinary stop substitution expected [$($expected)], got [$actual]"}
"ordinary stop substitution => $actual"
