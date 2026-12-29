param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$f=New-ToySlotProjection
$f.Rows[0].peer=[uint64]::MaxValue
$f.Registration.A.Peer=[uint64]::MaxValue
$f.Registration.A.SlotTick=9007199254741003UL
$f.Rows[0].tick=9007199254741003UL
$wide=Get-ToyPassiveFromSlot $f
if($wide.OriginalA.Fact.peer -isnot [uint64] -or $wide.OriginalA.Fact.peer -ne [uint64]::MaxValue -or
   $wide.OriginalA.Fact.tick -ne 9007199254741003UL){throw 'Native UInt64 width was lost.'}
'PASS slot-projection-preserves-native-width'
