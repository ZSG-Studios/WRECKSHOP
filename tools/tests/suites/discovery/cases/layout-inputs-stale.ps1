#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    foreach ($file in $inventory.Files | Where-Object { !(Test-Path -LiteralPath "$copy/$_") }) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$file"))
        Set-Content -LiteralPath "$copy/$file" -Value 'stand-in'
    }
    Invoke-Git $copy init -q
    Invoke-Git $copy add -A
    Invoke-Git $copy commit -q -m control
    $paths = @(Get-LayoutInputs $inventory)
    $inputHashes = Get-InputHashes $copy $paths
    Assert-Findings (Get-ResultState $copy $inputHashes $paths) 'current'
    $manifest = 'engine/wasmtime/crates/wasmtime/Cargo.toml'
    foreach ($file in $manifest, '.cargo/config.toml', 'Cargo.lock') {
        $original = [IO.File]::ReadAllBytes("$copy/$file")
        if ($file -ceq $manifest) { Remove-Item -LiteralPath "$copy/$file" }
        else { Add-Content -LiteralPath "$copy/$file" -Value '# changed' }
        $expected = if ($file -ceq $manifest) { 'stale: engine' } else { "stale: $file" }
        Assert-Findings (Get-ResultState $copy $inputHashes $paths) $expected
        [IO.File]::WriteAllBytes("$copy/$file", $original)
    }
}
