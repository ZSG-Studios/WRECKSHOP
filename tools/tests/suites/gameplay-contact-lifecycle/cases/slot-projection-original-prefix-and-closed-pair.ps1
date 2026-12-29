param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$f=New-ToySlotProjection
$gate=Get-ToyPassiveFromSlot $f
if ($gate.ClientB.Participant -cne 'B:1' -or $null -ne $gate.ClientB.Script -or
    $gate.OriginalA.SlotWitnessRef -cne $f.Registration.A.SlotWitnessRef -or
    $gate.OriginalA.Fact.sequence -ne 9007199254740993UL) {throw 'Original retained A slot projection changed.'}
$closed=Complete-LiveContactDenialScenarioFromSlots $f.Scenario $gate.OriginalA $f.Header $f.Rows $f.Registration $f.Closure
if ($closed.Physical.Authority.Count -ne 52 -or $closed.GuestVerdict -cne 'Missing-Daybreak') {throw 'Closed original slot pair changed.'}
'PASS slot-projection-original-prefix-and-closed-pair'
