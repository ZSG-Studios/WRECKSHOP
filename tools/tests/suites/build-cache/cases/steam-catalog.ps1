#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'launcher' {
    param($copy)
    # Observe the exact program arguments on both sides of Cargo's separator.
    $readCatalog = 'Get-Content "$PSScriptRoot/stub-catalog.txt"'
    Edit-File "$copy/tools/cargo.ps1" $readCatalog @'
Set-Content -LiteralPath "$PSScriptRoot/catalog-args.txt" -Value ($args -join ' ') -NoNewline
    Get-Content "$PSScriptRoot/stub-catalog.txt"
'@
    $observed = "$copy/tools/catalog-args.txt"
    $run = Invoke-Launcher $copy 'workspace/test' @('test', '-Offline')
    if ($run.Exit -or $run.Receipt.result -cne 'pass' -or $run.Receipt.build.features -cne 'default' -or
        $run.Receipt.command -ccontains 'wreckshop/steam' -or
        [IO.File]::ReadAllText($observed) -cne 'run --quiet --locked -p wreckshop --offline -- --catalog') {
        throw "Default catalog feature selection differs. $(Format-Run $run)"
    }
    $run = Invoke-Launcher $copy 'workspace/test' @('test', '-Steam', '-Offline')
    if ($run.Exit -or $run.Receipt.result -cne 'pass' -or $run.Receipt.build.features -cne 'default,steam' -or
        $run.Receipt.command -cnotcontains 'wreckshop/steam' -or
        [IO.File]::ReadAllText($observed) -cne 'run --quiet --locked -p wreckshop --features steam --offline -- --catalog') {
        throw "Steam catalog feature selection differs. $(Format-Run $run)"
    }
}
