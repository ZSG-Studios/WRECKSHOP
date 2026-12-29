param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Evidence.CausalOrder.BBaselineRef='synthetic-A'
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'Missing bound first-offer causal evidence.') { throw "Unexpected integrated result: $actual" }
'PASS crossed-original-baseline-refused'
