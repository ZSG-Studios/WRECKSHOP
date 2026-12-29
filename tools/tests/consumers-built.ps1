#Requires -Version 7.2
# R0 checks on built artifacts, run by the consumers-built command on the matching build.
# Build every package first with 'check'. NOT RUN.
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/consumers.ps1"
. "$toolsDirectory/workspace.ps1"
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/addons/scripts.ps1"
$list = Get-ConsumerList
$inventory = Get-Inventory
$exports = "$data/exports"
$scratch = "$data/tmp/r0-built-$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($scratch)

# Cargo decides whether the two programs are current, so no old binary is trusted.
Invoke-InWorkspace {
    $cargo = @('build', '--locked', '--package', 'wreckshop', '--package', 'wreckshop-worker')
    if ($Offline) { $cargo += '--offline' }
    Invoke-LoggedCargo $cargo
}
$worker = "$data/build/debug/wreckshop-worker.exe"
$program = "$data/build/debug/wreckshop.exe"

function Write-Check([string] $Id, [object[]] $Findings) {
    $found = @($Findings | Where-Object { $_ })
    $found | Write-Output
    Write-Output "$($found ? 'FAIL' : 'PASS') $Id"
}

# Reviewed first lines for the Windows pins below. Refresh the banners with the
# pins, independently of the receipts being checked. Odin includes its own path.
function Compare-GuestToolIdentity($Product, $Receipt, [hashtable] $PinHashes, [string] $OdinExecutable) {
    $language = $Product.Language
    $id = "movement-$language"
    $llvm = '21.1.4 (https://github.com/llvm/llvm-project 222fc11f2b8f25f6a0f4976272ef1bb7bf49521d)'
    $wasi = @("clang version $llvm", "LLD $llvm")
    $builtIn = 'missing: the linker is built into the compiler and reports no version'
    $pairs = @{
        rust = @('rustc 1.101.0 (4fe83d837 2026-12-22)', 'LLD 23.1.8 (https://github.com/rust-lang/llvm-project.git 92e03afdfa564c44fe05fac9cc43180df9a9859d)')
        c = $wasi
        cpp = $wasi
        luau = $wasi
        csharp = @('11.0.101', "LLD $llvm")
        zig = @('0.17.1', $builtIn)
        odin = @("$OdinExecutable version dev-2026-12-nightly:0cb00f8", $builtIn)
        c3 = @('C3 Compiler Version:       0.8.7', $builtIn)
        assemblyscript = @('Version 0.28.21', $builtIn)
    }
    if ($language -cnotin $pairs.Keys) { "consumers: $id has no pinned guest tool pair"; return }

    function Compare-GuestField([string] $Field, $Value, [string] $Expected) {
        if ($Value -isnot [string] -or ![string]::Equals($Value, $Expected, [StringComparison]::Ordinal)) {
            "consumers: $id $Field differs from the pinned guest identity"
        }
    }
    # Select by the frozen product, never by a language claimed in the receipt.
    Compare-GuestField 'subject' $Receipt.subject "addons/$language/movement"
    Compare-GuestField 'addon' $Receipt.addon $id
    Compare-GuestField 'language' $Receipt.language $language
    Compare-GuestField 'profile' $Receipt.profile $Product.Profile
    $reviewed = [ordered]@{
        rustPinSha256 = '9B739A3130A8C07EB17F0EDFD97405AD2C01A5CDFC6CFE5E841385A4176086B5'
        toolPinsSha256 = '0504DF9D4A348F1F5C18558D70B44D9710097DC00F3594D80EFDD0E55B0F59DC'
    }
    foreach ($key in $reviewed.Keys) {
        Compare-GuestField "checkout.$key" $PinHashes[$key] $reviewed[$key]
        Compare-GuestField "source.$key" $Receipt.source.$key $reviewed[$key]
    }
    $compiler, $linker = $pairs[$language]
    Compare-GuestField 'build.compiler' $Receipt.build.compiler $compiler
    Compare-GuestField 'build.linker' $Receipt.build.linker $linker
}

# The frozen nine: each needs exports that its latest passing receipt still describes.
$guestPins = @{
    rustPinSha256 = (Get-FileHash -LiteralPath "$toolsDirectory/windows/rust.psd1").Hash
    toolPinsSha256 = (Get-FileHash -LiteralPath "$toolsDirectory/windows/packages.psd1").Hash
}
$odinExecutable = [IO.Path]::GetFullPath((Join-Path $paths.odin $toolPackages.odin.Probe))
$products = foreach ($row in $list.Products) {
    $language, $profile, $file = $row.Split(' ')
    $direct = $profile -ceq 'direct'
    $payload = "$exports/addons/$language/movement/$($direct ? 'addon.wasm' : $file)"
    [pscustomobject]@{
        Language = $language; Profile = $profile; Direct = $direct; Payload = $payload
        Module = $direct ? $payload : "$exports/addons/runtimes/$profile.wasm"
        Kind = $direct ? 'direct' : ($profile -ceq 'dotnet' ? 'dotnet' : 'script')
    }
}
$stale = foreach ($product in $products) {
    $id = "movement-$($product.Language)"
    $subject = "$data/validation/addons/$($product.Language)/movement"
    $latest = Get-ChildItem -LiteralPath $subject -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if (!$latest -or !(Test-Path -LiteralPath "$latest/result.json")) { "consumers: $id has no build receipt"; continue }
    $built = Get-Content -LiteralPath "$latest/result.json" -Raw | ConvertFrom-Json
    if ($built.result -cne 'pass') { "consumers: the latest $id build did not pass" }
    $state = Get-ReceiptState $root $inventory $built
    if ($state -cne 'current') { "consumers: $id receipt is $state" }
    Compare-GuestToolIdentity $product $built $guestPins $odinExecutable
    foreach ($pair in @(@($product.Payload, $built.artifactSha256), @($product.Module, $built.moduleSha256))) {
        if (!(Test-Path -LiteralPath $pair[0] -PathType Leaf)) { "consumers: missing artifact $($pair[0])" }
        elseif ((Get-FileHash -LiteralPath $pair[0]).Hash -cne $pair[1]) { "consumers: $id export differs from its receipt" }
    }
}
Write-Check 'artifacts-current' $stale
if ($stale) { throw 'consumers: the artifacts are not current, so nothing else can be checked' }

Write-Check 'exports-built' $(foreach ($product in $products) {
    Compare-BuiltExports "movement-$($product.Language)" ([IO.File]::ReadAllBytes($product.Module)) $product.Kind $list
})

Write-Check 'no-build-paths' $(
    foreach ($file in @($products.Module) + @($products.Payload) | Sort-Object -Unique) {
        Test-BuildPaths ([IO.Path]::GetRelativePath($exports, $file).Replace('\', '/')) ([IO.File]::ReadAllBytes($file))
    }
)

Write-Check 'startup-catalog' $(
    $run = Invoke-Captured $program @('--catalog')
    if ($run.Failure -or ($run.Output -join "`n").Trim() -cne ($inventory.Catalog -join "`n")) { 'consumers: --catalog differs' }
    Test-Refusal 'an absent selector' 'unknown builtin' $program @('--catalog', 'movement-absent')
)

Write-Check 'startup-worker' $(
    foreach ($product in $products) {
        $arguments = @('--check-addon', $product.Profile) + @($(if (!$product.Direct) { $product.Module }))
        $run = Invoke-Captured $worker ($arguments + $product.Payload)
        if ($run.Failure) { "consumers: worker refused movement-$($product.Language): $($run.Failure)" }
        # Control: a damaged first byte, refused while loading.
        $bytes = [IO.File]::ReadAllBytes($product.Payload)
        $bytes[0] = $bytes[0] -bxor 0xFF
        $damaged = "$scratch/damaged-$($product.Language)"
        [IO.File]::WriteAllBytes($damaged, $bytes)
        $message = $product.Direct ? 'magic header not detected' : 'guest rejected payload'
        Test-Refusal "a damaged movement-$($product.Language)" $message $worker ($arguments + $damaged)
    }
    # Control: the Luau guest with one reply field changed, compiled like the real one. The
    # unchanged guest passes above.
    $script = $products | Where-Object Language -ceq 'luau'
    $source = Get-Content -LiteralPath "$root/addons/luau/movement/shared/src/addon.luau" -Raw
    if ($source -cnotmatch 'steps \+ 1') { 'consumers: the wrong-reply control found no reply field to change' }
    else {
        $packageRoot = "$scratch/wrong"
        [void][IO.Directory]::CreateDirectory("$packageRoot/shared/src")
        Set-Content -LiteralPath "$packageRoot/shared/src/addon.luau" -Value ($source -creplace 'steps \+ 1', 'steps + 2') -NoNewline
        $compilerLog = "$scratch/wrong.log"
        Invoke-InWorkspace { Build-ScriptPayload 'luau' "$packageRoot/wrong.luac" } | Out-Host
        Test-Refusal 'a guest with a wrong reply' 'wrong reply' $worker @('--check-addon', $script.Profile, $script.Module, "$packageRoot/wrong.luac")
    }
)

$dotnet = $products | Where-Object Language -ceq 'csharp'
Write-Check 'adapter-bytes' @(
    Compare-Artifact $dotnet.Module $list.Reference['dotnet.wasm']
    Compare-Artifact $dotnet.Payload $list.Reference['addon.wrkd']
)

# The new validator must accept the built module and refuse each damaged copy for its reason.
Write-Check 'validator-refuses' $(
    $framework = "$($paths.monowasi)/runtimes/wasi-wasm/lib/net11.0"
    $tool = "$data/build/debug/wreckshop-dotnet-pack.exe"
    if (!(Test-Path -LiteralPath "$root/tools/addons/dotnet/pack/Cargo.toml")) { 'consumers: the new validator does not exist yet' }
    else {
        Invoke-InWorkspace {
            $cargo = @('build', '--locked', '--package', 'wreckshop-dotnet-pack')
            if ($Offline) { $cargo += '--offline' }
            Invoke-LoggedCargo $cargo
        }
        $run = Invoke-Captured $tool @('check-image', $dotnet.Module, $framework)
        if ($run.Failure) { "consumers: the validator refused the built module: $($run.Failure)" }
        $bytes = [IO.File]::ReadAllBytes($dotnet.Module)
        foreach ($bad in $list.BadModules) {
            $file = "$scratch/$($bad.Id).wasm"
            [IO.File]::WriteAllBytes($file, (New-BadModule $bytes $bad))
            Test-Refusal "bad module $($bad.Id)" ($bad.Message.Replace('{Symbol}', $list.Names.Symbol)) $tool @('check-image', $file, $framework)
        }
    }
)

Remove-Item -LiteralPath $scratch -Recurse -Force
