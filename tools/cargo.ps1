# Pass arguments to Cargo at the repository root. Process settings are restored on return.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$data = Join-Path $root '.data'
foreach ($dir in 'build','cache/cargo','exports','logs','testing','tmp','tools','validation') {
    [IO.Directory]::CreateDirectory((Join-Path $data $dir)) | Out-Null
}

$environment = @{
    CARGO_HOME = "$data/cache/cargo"
    CARGO_TARGET_DIR = "$data/build"
    TMP = "$data/tmp"
    TEMP = "$data/tmp"
    TMPDIR = "$data/tmp"
}
if ($args -contains 'test') {
    $environment.BEVY_ASSET_ROOT = "$data/testing"
}
$cargo = 'cargo'
if ($env:OS -eq 'Windows_NT') {
    $pin = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'windows/rust.psd1')
    $rust = "$data/tools/rust/$($pin.Version)-$($pin.Target)"
    if (Test-Path -LiteralPath $rust) {
        $zigPath = "$data/tools/zig.path"
        $bin = "$data/tools/bin"
        if (!(Test-Path -LiteralPath $zigPath) -or !(Test-Path -LiteralPath "$bin/dlltool.exe")) {
            throw 'Complete setup with tools/windows/setup.ps1 -Zig <path to zig.exe>.'
        }
        $zig = (Get-Content -LiteralPath $zigPath -Raw).Trim()
        if (!(Test-Path -LiteralPath $zig -PathType Leaf)) {
            throw 'Zig moved. Run tools/windows/setup.ps1 with the new -Zig path.'
        }
        $zigDir = Split-Path -Parent $zig
        $cargo = "$rust/bin/cargo.exe"
        $toolBin = "$rust/lib/rustlib/$($pin.Target)/bin"
        $environment.Path = "$bin;$rust/bin;$toolBin;$zigDir;$env:Path"
        $environment.RUSTC = "$rust/bin/rustc.exe"
        $environment.RUSTDOC = "$rust/bin/rustdoc.exe"
        $environment.ZIG_LIB_DIR = "$zigDir/lib"
        $environment.ZIG_GLOBAL_CACHE_DIR = "$data/cache/zig/global"
        $environment.ZIG_LOCAL_CACHE_DIR = "$data/cache/zig/local"
        $environment.CC_x86_64_pc_windows_gnu = 'zig-cc.exe'
        $environment.CXX_x86_64_pc_windows_gnu = 'zig-cxx.exe'
        $environment.AR_x86_64_pc_windows_gnu = 'zig-ar.exe'
        # Preserve Zig's debug undefined-behavior checks when Rust performs the final link.
        $environment.CFLAGS_x86_64_pc_windows_gnu = '-fsanitize-trap=undefined'
        $environment.CXXFLAGS_x86_64_pc_windows_gnu = '-fsanitize-trap=undefined'
    }
}

$previous = @{}
Push-Location -LiteralPath $root
try {
    foreach ($name in $environment.Keys) {
        $previous[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name, $environment[$name], 'Process')
    }
    & $cargo @args
    $result = $LASTEXITCODE
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
    Pop-Location
}
exit $result
