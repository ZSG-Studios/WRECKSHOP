#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'runtime' {
    param($copy)
    $vm = Get-RuntimeKey $copy 'luau'
    $managed = Get-RuntimeKey $copy 'dotnet'
    foreach ($path in 'Cargo.toml', 'Cargo.lock', '.cargo/config.toml', 'tools/windows/rust.psd1', 'tools/addons/dotnet/pack/Cargo.toml') {
        $file = "$copy/$path"
        $original = [IO.File]::ReadAllBytes($file)
        try {
            Add-Content -LiteralPath $file -Value '# changed'
            if ((Get-RuntimeKey $copy 'dotnet') -ceq $managed -or (Get-RuntimeKey $copy 'luau') -cne $vm) {
                throw "Only the managed runtime must track $path."
            }
        } finally { [IO.File]::WriteAllBytes($file, $original) }
        if ((Get-RuntimeKey $copy 'dotnet') -cne $managed) { throw "Restoring $path did not recover the managed runtime key." }
    }
}
