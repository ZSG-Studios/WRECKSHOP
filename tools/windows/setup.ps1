# Prepare a portable Windows GNU toolchain without modifying global Rust or PATH.
param([string] $Zig)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$data = Join-Path $root '.data'
$pin = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'rust.psd1')
$id = "$($pin.Version)-$($pin.Target)"
$rust = "$data/tools/rust/$id"
$bin = "$data/tools/bin"
$cache = "$data/cache/downloads"
$zigPath = "$data/tools/zig.path"
if (!$Zig -and (Test-Path -LiteralPath $zigPath)) {
    $Zig = (Get-Content -LiteralPath $zigPath -Raw).Trim()
}
if (!$Zig) { $Zig = (Get-Command zig.exe -ErrorAction Stop).Source }
$Zig = (Resolve-Path -LiteralPath $Zig).Path
if ((Split-Path -Leaf $Zig) -ne 'zig.exe' -or
    !(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $Zig) 'lib/std/std.zig'))) {
    throw 'Specify -Zig with the path to zig.exe in an unpacked Zig distribution.'
}

foreach ($dir in $rust,$bin,$cache,"$data/tmp") {
    [IO.Directory]::CreateDirectory($dir) | Out-Null
}
$previous = @($env:TEMP, $env:TMP, $env:TMPDIR)
try {
    $env:TEMP = $env:TMP = $env:TMPDIR = "$data/tmp"
    foreach ($name in $pin.Components.Keys) {
        $base = "$name-$id"
        $archive = "$cache/$base.tar.xz"
        if (!(Test-Path -LiteralPath $archive)) {
            $url = "https://static.rust-lang.org/dist/$($pin.Date)/$base.tar.xz"
            & curl.exe --fail --location --proto '=https' --show-error --silent --retry 2 --output $archive $url
            if ($LASTEXITCODE) { throw "Download failed for $name" }
        }
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $pin.Components[$name]) {
            throw "Checksum mismatch for $archive"
        }
        $component = if ($name -eq 'rust-std') { "rust-std-$($pin.Target)" } else { $name }
        & tar.exe -xf $archive -C $rust --strip-components 2 "$base/$component"
        if ($LASTEXITCODE) { throw "Extraction failed for $name" }
    }

    $rustc = "$rust/bin/rustc.exe"
    & $rustc --edition 2024 (Join-Path $PSScriptRoot 'zig.rs') -o "$bin/dlltool.exe"
    if ($LASTEXITCODE) { throw 'Cannot compile the native tool launcher.' }
    foreach ($name in 'zig-cc','zig-cxx','zig-ar') {
        Copy-Item -LiteralPath "$bin/dlltool.exe" -Destination "$bin/$name.exe" -Force
    }
    [IO.File]::WriteAllText($zigPath, $Zig, [Text.UTF8Encoding]::new($false))
    & $rustc -V
    & "$rust/bin/cargo.exe" -V
} finally {
    $env:TEMP, $env:TMP, $env:TMPDIR = $previous
}
