#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    $null = Invoke-Launcher $copy '' 'test'
    $state = { (Invoke-Launcher $copy '' 'stale').Output.Trim() }
    $now = & $state
    if ($now -cnotmatch '^workspace/test/\S+ current$') { throw "fresh receipt: $now" }
    foreach ($file in 'engine/wasmtime/crates/wasmtime/src/lib.rs', '.cargo/config.toml', 'tools/cargo.ps1', 'tools/wreckshop.ps1',
            'tools/addons/dotnet/pack/src/main.rs') {
        $original = [IO.File]::ReadAllBytes("$copy/$file")
        Add-Content -LiteralPath "$copy/$file" -Value '# changed'
        $now = & $state
        $expected = if ($file -clike 'engine/*') { 'engine' }
            elseif ($file -clike 'tools/addons/dotnet/pack/*') { 'tools/addons/dotnet/pack' }
            else { $file }
        if ($now -cnotmatch " stale: $([regex]::Escape($expected))") { throw "after $file changed: $now" }
        [IO.File]::WriteAllBytes("$copy/$file", $original)
    }
    $now = & $state
    if ($now -cnotmatch ' current$') { throw "restored: $now" }
}
