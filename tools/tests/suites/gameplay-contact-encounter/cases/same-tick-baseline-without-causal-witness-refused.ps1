param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Evidence.Remove('CausalOrder')
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'Missing independent first-offer causal evidence.') { throw "Unexpected integrated result: $actual" }
'PASS same-tick-baseline-without-causal-witness-refused'
