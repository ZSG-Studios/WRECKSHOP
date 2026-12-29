#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../layout/rust-inventory.ps1"

. "$PSScriptRoot/../fixtures.ps1"
$source = @{ Module = 'timing::tests'; File = 'timing.rs' }
$text = @('    #[test]', '    fn visible() {}') -join [Environment]::NewLine
if ((Read-RustInventoryCases $text '    ' $source) -cne 'timing::tests::visible') { throw 'Missing baseline case.' }
$extra = @('    #[test]', '    #[ignore]', '    fn omitted() {}') -join [Environment]::NewLine
Assert-ContractRefusal {
    Read-RustInventoryCases ($text + [Environment]::NewLine + $extra) '    ' $source
} -Reasons 'timing::tests contains an ignored or unrecognized test declaration'
