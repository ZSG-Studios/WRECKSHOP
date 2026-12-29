param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Evidence.CausalOrder.SourceRef='unrelated-order-source'
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'First-offer causal source differs.') { throw "Unexpected integrated result: $actual" }
'PASS unrelated-order-source-refused'
