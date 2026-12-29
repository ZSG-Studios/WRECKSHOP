#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
if ($args.Count) { throw 'Contact denial fixture does not accept arguments' }

function Assert-ContactDenialCases([string[]] $Rows) {
    $expected = @(
        'exact-12-targets-ordinary-lead','complete-physical-and-fresh-cue',
        'hold-repeat','exit-early','missing-final','missing-denied-read',
        'old-begin-cue','missing-recipient','duplicate-source',
        'coercion-authority-body','coercion-authority-owner','coercion-authority-edge',
        'coercion-cue-role','coercion-cue-body','coercion-cue-begin',
        'coercion-denied-begin','coercion-restored-begin',
        'projected-witness-roundtrip','duplicate-witness-field'
    )
    if ($Rows.Count -ne $expected.Count) { throw 'Contact denial case count mismatch' }
    for ($index = 0; $index -lt $expected.Count; $index++) {
        if ($Rows[$index] -cne "PASS $($expected[$index])") {
            throw "Contact denial case order or ID mismatch at $index"
        }
    }
}

$rows = @(& {
. "$PSScriptRoot/contact-denial/witness.ps1"
. "$PSScriptRoot/contact-denial/coercion-cases.ps1"
$fixture = New-Witness
$fixture.SchemaVersion = 1
$json = ConvertTo-Json -InputObject $fixture -Depth 8 -Compress
$parsed = Read-LiveContactDenialWitness $json
$result = Compare-QA46PhysicalTrial @parsed
if ($result.ComparedAuthorityRows -ne 52 -or $result.RestoredCueId -cne 'new-cue') { throw 'Projected witness round-trip differs' }
'PASS projected-witness-roundtrip'
$duplicate = '{"SchemaVersion":1,' + $json.Substring(1)
$reason = $null
try { $null = Read-LiveContactDenialWitness $duplicate } catch { $reason = $_.Exception.Message }
if ($reason -cne 'Unexpected or duplicate witness field') { throw "Duplicate witness field did not refuse: $reason" }
'PASS duplicate-witness-field'

})
Assert-ContactDenialCases $rows
$rows
. "$PSScriptRoot/contact-denial/joined-cases.ps1"
