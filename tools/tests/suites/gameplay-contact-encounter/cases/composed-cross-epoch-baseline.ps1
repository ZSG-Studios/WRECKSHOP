param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Baselines[1].Epoch=8L
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'Contact encounter baseline differs: B') { throw "Unexpected integrated result: $actual" }
'PASS composed-cross-epoch-baseline'
