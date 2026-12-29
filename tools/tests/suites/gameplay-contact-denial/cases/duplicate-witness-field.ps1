param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$fixture = New-Witness
$fixture.SchemaVersion = 1
$json = ConvertTo-Json -InputObject $fixture -Depth 8 -Compress
$duplicate = '{"SchemaVersion":1,' + $json.Substring(1)
$reason = $null
try { $null = Read-LiveContactDenialWitness $duplicate } catch { $reason = $_.Exception.Message }
if ($reason -cne 'Unexpected or duplicate witness field') { throw "Duplicate witness field did not refuse: $reason" }
'PASS duplicate-witness-field'
