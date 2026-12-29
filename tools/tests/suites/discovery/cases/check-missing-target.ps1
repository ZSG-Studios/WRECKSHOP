#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Edit-File "$copy/tools/addons/catalog.psd1" "Id = 'zig';" "Id = 'gone';"
    $run = Invoke-Launcher $copy 'workspace/addons' 'addons'
    if (!$run.Exit -or $run.Receipt.counts.expected -ne 9 -or
        $run.Output -cnotmatch 'No compiler target for movement-zig') { throw $run.Output }
}
