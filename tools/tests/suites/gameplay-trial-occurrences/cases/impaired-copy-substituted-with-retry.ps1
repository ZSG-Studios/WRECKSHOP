#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$f=New-RP45Case impaired
(@($f.AuthorityCapture | Where-Object {$_.eventKind -ceq 'collected' -and $_.copy -eq 1})[0]).occurrenceRef=31
$expected='Collected release or copy lost its original observed occurrence'
$actual=try{
    $r=Assert-LiveTrialOccurrenceClosure @f
    if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
}catch{$_.Exception.Message}
if($actual -cne $expected){throw "copy substituted with retry expected [$($expected)], got [$actual]"}
"copy substituted with retry => $actual"
