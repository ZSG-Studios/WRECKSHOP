param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$v=$encounter.Journal.Rows
$encounter.Journal.Rows=@(Reset-EncounterOrdinals ($v[0..45]+@($v[47],$v[46])+$v[48..56]))
$swapped=Compare-ContactDenialNumericFixture @encounter
if($swapped.CueProjection.Deliveries.A.PublishSequence -ne 48 -or $swapped.CueProjection.Deliveries.B.PublishSequence -ne 47){
    throw 'Recipient publication order was reassigned'
}
'PASS either genuine recipient publication order'
