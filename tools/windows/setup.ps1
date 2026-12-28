#Requires -Version 7.2
# Provision the project-local compilers without changing system PATH or installing workloads.
[CmdletBinding()]
param([switch] $Offline, [switch] $EngineTests)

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
    if ($EngineTests) {
        foreach ($target in $pin.EngineTests.Keys | Sort-Object) {
            $base = "rust-std-$($pin.Version)-$target"
            $url = "https://static.rust-lang.org/dist/$($pin.Date)/$base.tar.xz"
            $library = $pin.EngineTests[$target]
            Install-ToolArchive $target $url $library.Hash $Destination "lib/rustlib/$target/lib/libcore-*.rlib" 2 "$base/rust-std-$target" -Size $library.Size
        }
    }
    foreach ($name in $pin.ImportLibraries) { New-ImportLibrary $name "$Destination/$libraries/self-contained" }
}

Invoke-InWorkspace {
    foreach ($name in $toolPackages.Keys | Sort-Object) { Install-ToolPackage $name }
    # Plain setup keeps an intact folder that also has the engine test libraries.
    if ($EngineTests -or (Compare-ToolRecord $rust (Get-RustPins -EngineTests))) {
        Install-ToolFolder $rust (Get-RustPins -EngineTests:$EngineTests) { param($folder) Install-Rust $folder }
    }
    Install-ToolFolder $bin (Get-ShimPins) {
        param($folder)
        # Cargo's settings do not reach a direct rustc call, so name the linker here too.
        Invoke-Compiler "$rust/bin/rustc.exe" --edition 2024 -C "linker=$env:CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER" `
            -C link-self-contained=yes "$PSScriptRoot/zig.rs" -o "$folder/zig-cc.exe"
        foreach ($name in 'zig-cxx','zig-ar') {
            Copy-Item -LiteralPath "$folder/zig-cc.exe" -Destination "$folder/$name.exe"
        }
    }
    Write-Host 'Windows toolchain ready under .data/tools.'
}
