#Requires -Version 7.2
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('setup', 'doctor')][string] $Command)

$ErrorActionPreference = 'Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Linux x64 is required.'
}

$root = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
$manifest = "$PSScriptRoot/toolchain.psd1"
$pins = Import-PowerShellDataFile -LiteralPath $manifest
$manifestHash = (Get-FileHash -LiteralPath $manifest).Hash
$data = "$root/.data/linux"
$tools = "$data/tools"
$stage = "$data/tools.installing"
$rustTarget = $pins.Target
$paths = @(
    'rust/bin/cargo', 'rust/bin/rustc', 'rust/bin/rustdoc', "rust/lib/rustlib/$rustTarget/bin/rust-lld",
    'powershell/pwsh', 'xmake'
)

function Expand-PinnedTar([string] $Archive, [string] $Destination, [int] $Strip, [string] $Member) {
    $arguments = @('-xf', $Archive, '-C', $Destination, "--strip-components=$Strip")
    if ($Member) { $arguments += $Member }
    & /usr/bin/tar @arguments
    if ($LASTEXITCODE) { throw "Extraction failed: $Archive ($LASTEXITCODE)" }
}

if ($Command -eq 'setup') {
    if ((Test-Path -LiteralPath $tools) -or (Test-Path -LiteralPath $stage)) {
        throw 'A completed or partial Linux installation already exists. Preserve it before any replacement.'
    }
    $archives = @{}
    foreach ($key in $pins.Archives.Keys) {
        $pin = $pins.Archives[$key]
        $file = [IO.Path]::GetFileName(([uri]$pin.Url).AbsolutePath)
        $archive = "$data/cache/downloads/$file"
        if (!(Test-Path -LiteralPath $archive -PathType Leaf)) { throw "Missing offline archive $file" }
        if ((Get-FileHash -LiteralPath $archive).Hash -ine $pin.Sha256) { throw "Archive checksum differs: $file" }
        $archives[$key] = $archive
    }

    [void](New-Item -ItemType Directory -Path $stage)
    [void](New-Item -ItemType Directory -Path "$stage/rust", "$stage/powershell")
    $native = "$($pins.RustVersion)-$rustTarget"
    $wasm = "$($pins.RustVersion)-wasm32-unknown-unknown"
    Expand-PinnedTar $archives.rustc "$stage/rust" 2 "rustc-$native/rustc"
    Expand-PinnedTar $archives.cargo "$stage/rust/bin" 3 "cargo-$native/cargo/bin/cargo"
    Expand-PinnedTar $archives['native-std'] "$stage/rust" 2 "rust-std-$native/rust-std-$rustTarget/lib"
    Expand-PinnedTar $archives['wasm-std'] "$stage/rust" 2 "rust-std-$wasm/rust-std-wasm32-unknown-unknown/lib"
    Expand-PinnedTar $archives.pwsh "$stage/powershell" 0 ''
    [IO.File]::Copy($archives.xmake, "$stage/xmake")
    & /usr/bin/chmod u+x "$stage/powershell/pwsh" "$stage/xmake"
    if ($LASTEXITCODE) { throw 'Could not mark the pinned launchers executable.' }

    $files = [ordered]@{}
    foreach ($path in $paths) { $files[$path] = (Get-FileHash -LiteralPath "$stage/$path").Hash }
    [ordered]@{ manifestSha256 = $manifestHash; target = $rustTarget; executables = $files } |
        ConvertTo-Json | Set-Content -LiteralPath "$stage/receipt.json"
    [IO.Directory]::Move($stage, $tools)
    "Linux tools staged under $tools."
    return
}

$receipt = Get-Content -Raw -LiteralPath "$tools/receipt.json" | ConvertFrom-Json -AsHashtable
if ($receipt.manifestSha256 -cne $manifestHash -or $receipt.target -cne $rustTarget) {
    throw 'Installed Linux tools do not match the manifest.'
}
foreach ($path in $paths) {
    if ((Get-FileHash -LiteralPath "$tools/$path").Hash -cne $receipt.executables[$path]) {
        throw "Installed tool hash differs: $path"
    }
    $probe = if ($path.EndsWith('/rustc')) { '-vV' } else { '--version' }
    $start = [Diagnostics.ProcessStartInfo]::new("$tools/$path")
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $root
    $start.ArgumentList.Add($probe)
    $start.Environment['XMAKE_GLOBALDIR'] = "$data/cache/xmake"
    $start.Environment['XMAKE_CONFIGDIR'] = "$data/target/xmake"
    $child = [Diagnostics.Process]::Start($start)
    try {
        $child.WaitForExit()
        if ($child.ExitCode) { throw "Native tool probe failed: $path ($($child.ExitCode))" }
    } finally {
        $child.Dispose()
    }
}
foreach ($target in $rustTarget, 'wasm32-unknown-unknown') {
    $standard = & "$tools/rust/bin/rustc" --print target-libdir --target $target
    if ($LASTEXITCODE -or !$standard -or !$standard.StartsWith("$tools/rust/lib/rustlib/$target/") -or
        !(Get-ChildItem -LiteralPath $standard -Filter 'libcore-*.rlib' -File | Select-Object -First 1)) {
        throw "Missing selected Rust standard library: $target"
    }
}
