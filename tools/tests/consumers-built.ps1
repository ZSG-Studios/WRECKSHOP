#Requires -Version 7.2
# R0 checks on built artifacts. They need the HEAVY slot: run 'check' and 'build' first.
# NOT RUN. With -Reference <folder> the packer output is compared byte for byte.
param([string] $Reference)
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/consumers.ps1"
. "$toolsDirectory/workspace.ps1"
$list = Get-ConsumerList
$inventory = Get-Inventory
$targets = (Import-PowerShellDataFile "$toolsDirectory/addons/catalog.psd1").Targets
$exports = "$data/exports"
$worker = "$data/build/debug/wreckshop-worker.exe"
$program = "$data/build/debug/wreckshop.exe"
foreach ($path in $worker, $program) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "consumers: missing artifact $path" }
}

$findings = @()
$catalog = @(& $program --catalog)
if ($LASTEXITCODE -or ($catalog -join "`n") -cne ($inventory.Catalog -join "`n")) { $findings += 'consumers: --catalog differs' }

$runtimes = @{ quickjs = 'script'; luau = 'script'; dotnet = 'dotnet' }
foreach ($package in $inventory.Packages | Where-Object State -eq 'current') {
    $target = $targets | Where-Object Id -eq $package.Language
    $direct = $target.Profile -eq 'direct'
    $payload = "$exports/$($package.Path)/$($direct ? 'addon.wasm' : $target.File)"
    $module = $direct ? $payload : "$exports/addons/runtimes/$($target.Profile).wasm"
    if (!(Test-Path -LiteralPath $payload) -or !(Test-Path -LiteralPath $module)) {
        $findings += "consumers: missing artifact for $($package.Id)"
        continue
    }
    $profile = $direct ? 'direct' : $runtimes[$target.Profile]
    $findings += @(Compare-BuiltExports $package.Id ([IO.File]::ReadAllBytes($module)) $profile $list)
    $arguments = $direct ? @('--check-addon', $target.Profile, $payload) : @('--check-addon', $target.Profile, $module, $payload)
    & $worker @arguments | Out-Host
    if ($LASTEXITCODE) { $findings += "consumers: worker refused $($package.Id)" }

    # Control: a damaged payload must be refused.
    $bytes = [IO.File]::ReadAllBytes($payload)
    $bytes[0] = $bytes[0] -bxor 0xFF
    $damaged = "$data/tmp/r0-damaged-$([guid]::NewGuid().ToString('N'))"
    [IO.File]::WriteAllBytes($damaged, $bytes)
    try {
        $arguments[-1] = $damaged
        & $worker @arguments | Out-Host
        if (!$LASTEXITCODE) { $findings += "consumers: worker accepted a damaged $($package.Id)" }
    } finally { Remove-Item -LiteralPath $damaged }
}

# Control: a selector for an absent addon must fail and print no other package.
$absent = @(& $program --catalog movement-absent 2>$null)
if (!$LASTEXITCODE -or $absent) { $findings += 'consumers: an absent selector did not fail cleanly' }

# Control: a guest that accepts the request but writes no reply must be refused.
$script = $targets | Where-Object Id -eq 'javascript'
$module = "$exports/addons/runtimes/$($script.Profile).wasm"
if (Test-Path -LiteralPath $module) {
    $wrong = "$data/tmp/r0-wrong-reply-$([guid]::NewGuid().ToString('N')).js"
    Set-Content -LiteralPath $wrong -Value '(() => function bind(record) { return function exchange() { return true; }; })();' -NoNewline
    try {
        & $worker --check-addon $script.Profile $module $wrong | Out-Host
        if (!$LASTEXITCODE) { $findings += 'consumers: worker accepted a guest with a wrong reply' }
    } finally { Remove-Item -LiteralPath $wrong }
} else { $findings += 'consumers: missing artifact for the wrong-reply control' }

if ($Reference) {
    $findings += @(Compare-Artifact "$Reference/dotnet.wasm" "$exports/addons/runtimes/dotnet.wasm")
    $managed = ($targets | Where-Object Profile -eq 'dotnet').File
    $findings += @(Compare-Artifact "$Reference/$managed" "$exports/addons/csharp/movement/$managed")
}
if ($findings) { throw "R0 built findings:`n$($findings -join "`n")" }
Write-Output "R0 built checks passed$($Reference ? '' : ' (packer bytes not compared: no -Reference)')."
