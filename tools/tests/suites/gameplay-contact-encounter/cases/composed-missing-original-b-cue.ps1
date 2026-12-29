param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$encounter=New-ContactNumericFixture
$encounter.Clients.B.Rows=@($encounter.Clients.B.Rows | Where-Object kind -CNE 'client_cue')
$actual=try { $null=Compare-ContactDenialNumericFixture @encounter; 'accepted' } catch { $_.Exception.Message }
if ($actual -cne 'Incomplete delivery') { throw "Unexpected integrated result: $actual" }
'PASS composed-missing-original-B-cue'
