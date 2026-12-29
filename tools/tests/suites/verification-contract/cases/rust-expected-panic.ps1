#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../layout/rust-inventory.ps1"

$source = @{ Module = 'timing::tests'; File = 'timing.rs'; ExpectedPanic = 'rejects_origin' }
$text = @(
    '    #[test]'
    '    #[should_panic(expected = "expected timing failure")]'
    '    fn rejects_origin() {}'
    '    #[test]'
    '    fn accepts_origin() {}'
) -join [Environment]::NewLine
$actual = @(Read-RustInventoryCases $text '    ' $source)
if (($actual -join ',') -cne 'timing::tests::rejects_origin,timing::tests::accepts_origin') {
    throw 'Timing inventory must preserve both the expected panic and the ordinary case.'
}
