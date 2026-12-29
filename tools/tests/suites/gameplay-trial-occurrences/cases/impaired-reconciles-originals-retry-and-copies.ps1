#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$leg='impaired'
$f=New-RP45Case $leg
$r=Assert-LiveTrialOccurrenceClosure @f
$copies=if($leg -ceq 'zero'){0}else{2}
if($r.Status -cne 'proved' -or $r.ObservedOccurrences -ne 6 -or $r.KnownNotAppended -ne 1 -or
    $r.ObservedCopies -ne $copies){throw "Wrong $leg reconciliation"}
"$leg => six observed occurrences, one known non-append, $copies copies"
