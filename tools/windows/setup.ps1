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
. "$PSScriptRoot/toolchain.ps1"
$cache = "$data/cache/downloads"
$bin = "$data/tools/bin"
[void][IO.Directory]::CreateDirectory($cache)

function Install-Rust([string] $Destination) {
    $id = "$($pin.Version)-$($pin.Target)"
    $libraries = "lib/rustlib/$($pin.Target)/lib"
    $probes = @{
        cargo = 'bin/cargo.exe'
        rustfmt = 'bin/rustfmt.exe'
        rustc = 'bin/rustc.exe'
        'rust-mingw' = "$libraries/self-contained/libunwind.a"
        'rust-std' = "$libraries/libstd-*.rlib"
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
        Install-ToolArchive $name $url $pin.Components[$name] $Destination $probes[$name] 2 "$base/$component"
    }
    foreach ($name in $pin.ImportLibraries) { New-ImportLibrary $name "$Destination/$libraries/self-contained" }
}

Invoke-InWorkspace {
    foreach ($name in ($packages.Keys | Sort-Object)) {
        $p = $packages[$name]
        Install-ToolArchive $name $p.Url $p.Hash $paths[$name] $p.Probe $p.Strip -FileName $p.FileName
    }

    # A folder under its final name is complete and recorded. An interrupted install starts over.
    if (!(Test-Path -LiteralPath $rust)) {
        $partial = "$rust.partial"
        if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Recurse -Force }
        Install-Rust $partial
        Write-ToolRecord $partial (Get-RustPins)
        [IO.Directory]::Move($partial, $rust)
    }
    $findings = @(Compare-ToolRecord $rust (Get-RustPins))
    if ($findings) { throw "$($findings -join "`n")`nRemove $rust and run setup again." }

    if (Compare-ToolRecord $bin (Get-ShimPins)) {
        if (Test-Path -LiteralPath $bin) { Remove-Item -LiteralPath $bin -Recurse -Force }
        [void][IO.Directory]::CreateDirectory($bin)
        # Cargo's settings do not reach a direct rustc call, so name the linker here too.
        $linker = "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe"
        Invoke-Compiler "$rust/bin/rustc.exe" --edition 2024 -C "linker=$linker" -C link-self-contained=yes `
            "$PSScriptRoot/zig.rs" -o "$bin/zig-cc.exe"
        foreach ($name in 'zig-cxx','zig-ar') {
            Copy-Item -LiteralPath "$bin/zig-cc.exe" -Destination "$bin/$name.exe"
        }
        Write-ToolRecord $bin (Get-ShimPins)
    }
    Write-Host 'Windows toolchain ready under .data/tools.'
}
