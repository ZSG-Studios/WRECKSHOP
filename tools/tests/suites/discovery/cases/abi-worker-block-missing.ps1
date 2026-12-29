#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    New-AbiLauncher $copy -Foreign
    $stub = "$copy/tools/stub-test.txt"
    $text = Get-Content -LiteralPath $stub -Raw
    $block = [regex]::Match($text, '(?s) +Running [^\n]*\\wreckshop_worker-.*?(?= +Running )')
    if (!$block.Success) { throw 'No worker block to remove.' }
    Set-Content -LiteralPath $stub -Value $text.Remove($block.Index, $block.Length) -NoNewline
    [void](Assert-AbiRun $copy ($foreignFindings + 'results: no cases executed' + @(
        $inventory.UnitTests.wreckshop_worker | ForEach-Object { "results: missing case wreckshop_worker: $_" })))
}
