param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Evidence=$null
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'Missing independent contact encounter evidence.') { throw "Unexpected integrated result: $actual" }
'PASS composed-no-external-evidence'
