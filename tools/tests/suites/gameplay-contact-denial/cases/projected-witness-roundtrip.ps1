param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$fixture = New-Witness
$fixture.SchemaVersion = 1
$json = ConvertTo-Json -InputObject $fixture -Depth 8 -Compress
$parsed = Read-LiveContactDenialWitness $json
$result = Compare-QA46PhysicalTrial @parsed
if ($result.ComparedAuthorityRows -ne 52 -or $result.RestoredCueId -cne 'new-cue') { throw 'Projected witness round-trip differs' }
'PASS projected-witness-roundtrip'
