#Requires -Version 7.2
# Provision the project-local compilers without changing system PATH or installing workloads.
[CmdletBinding()]
param([switch] $Offline)

$ErrorActionPreference = 'Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'This toolchain targets Windows x64.'
}
. "$PSScriptRoot/archives.ps1"
. "$PSScriptRoot/../workspace.ps1"
$cache = "$data/cache/downloads"
$bin = "$data/tools/bin"
foreach ($dir in $bin, $cache) { [void][IO.Directory]::CreateDirectory($dir) }

Invoke-InWorkspace {
    $id = "$($pin.Version)-$($pin.Target)"
    $probes = @{
        cargo = 'bin/cargo.exe'
        rustfmt = 'bin/rustfmt.exe'
        rustc = 'bin/rustc.exe'
        'rust-mingw' = "lib/rustlib/$($pin.Target)/lib/self-contained/libstdc++.a"
        'rust-std' = "lib/rustlib/$($pin.Target)/lib/libstd-*.rlib"
        'wasm-std' = 'lib/rustlib/wasm32-unknown-unknown/lib/libcore-*.rlib'
    }
    foreach ($name in $pin.Components.Keys) {
        $base = "$name-$id"
        $component = if ($name -eq 'rust-std') { "rust-std-$($pin.Target)" } else { $name }
        if ($name -eq 'rustfmt') { $component = 'rustfmt-preview' }
        if ($name -eq 'wasm-std') {
            $base = "rust-std-$($pin.Version)-wasm32-unknown-unknown"
            $component = 'rust-std-wasm32-unknown-unknown'
        }
        $url = "https://static.rust-lang.org/dist/$($pin.Date)/$base.tar.xz"
        Install-ToolArchive $name $url $pin.Components[$name] $rust $probes[$name] 2 "$base/$component"
    }
    foreach ($name in ($packages.Keys | Sort-Object)) {
        $p = $packages[$name]
        Install-ToolArchive $name $p.Url $p.Hash $paths[$name] $p.Probe $p.Strip -FileName $p.FileName
    }

    $shim = Join-Path $PSScriptRoot 'zig.rs'
    $stamp = "$bin/.launcher"
    $key = "$id-$((Get-FileHash -LiteralPath $shim).Hash)"
    $names = 'dlltool','zig-cc','zig-cxx','zig-ar'
    $missing = $names | Where-Object { !(Test-Path -LiteralPath "$bin/$_.exe") }
    if ($missing -or !(Test-Path -LiteralPath $stamp) -or (Get-Content -LiteralPath $stamp -Raw) -ne $key) {
        Invoke-Compiler "$rust/bin/rustc.exe" --edition 2024 $shim -o "$bin/dlltool.exe"
        foreach ($name in $names[1..3]) {
            Copy-Item -LiteralPath "$bin/dlltool.exe" -Destination "$bin/$name.exe" -Force
        }
        [IO.File]::WriteAllText($stamp, $key)
    }
    Write-Host 'Windows toolchain ready under .data/tools.'
}
