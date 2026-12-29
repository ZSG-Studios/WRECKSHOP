#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../layout/rust-inventory.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$source = @{ Module = 'timing::tests'; File = 'timing.rs'; ExpectedPanic = 'rejects_origin' }
$marker = '    #[should_panic(expected = "timing failure")]'
$lines = @('    #[test]', $marker, '    fn rejects_origin() {}', '    #[test]', '    fn accepts_origin() {}')
$baseline = @(Read-RustInventoryCases ($lines -join [Environment]::NewLine) '    ' $source)
if ($baseline.Count -ne 2) { throw 'Expected the complete baseline inventory.' }
$changed = $lines[0,2,3,1,4]
Assert-ContractRefusal {
    Read-RustInventoryCases ($changed -join [Environment]::NewLine) '    ' $source
} -Reasons 'timing::tests expects the panic annotation only on rejects_origin.'
