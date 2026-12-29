param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$positive = New-Witness
$result = Compare-QA46PhysicalTrial @positive
if ($result.ComparedAuthorityRows -ne 52 -or $result.RestoredCueId -cne 'new-cue') { throw 'Positive witness mismatch' }
'PASS complete-physical-and-fresh-cue'
