#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
$f.Projection.Coverage.B=$f.Projection.Coverage.B[0..56]
$expected='unavailable: Missing final B observation'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "missing final B expected [$($expected)], got [$actual]"}
"missing final B => $actual"
