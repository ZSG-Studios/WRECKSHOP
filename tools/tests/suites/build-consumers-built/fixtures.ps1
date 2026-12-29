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
$dotnet = $products | Where-Object Language -ceq 'csharp'
