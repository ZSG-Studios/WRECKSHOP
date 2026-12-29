param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Evidence.CausalOrder.Remove('BBaselineOrdinal')
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'Both original baselines must be recorded before the first offer.') { throw "Unexpected integrated result: $actual" }
'PASS missing-original-baseline-ordinal-refused'
