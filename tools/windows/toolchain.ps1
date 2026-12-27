# Import libraries and installed-file records for the Rust toolchain and the Zig shims.

# Quoted flags stay out of Invoke-Compiler's own parameters.
# Make lib<name>.a from the pinned Zig's own definition of that Windows library.
function New-ImportLibrary([string] $Name, [string] $Destination) {
    $library = "$Destination/lib$Name.a"
    if (Test-Path -LiteralPath $library) { throw "rust-mingw already carries lib$Name.a. Remove $Name from rust.psd1." }
    $definitions = "$($paths.zig)/lib/libc/mingw"
    $source = "$definitions/lib-common/$Name.def"
    if (!(Test-Path -LiteralPath $source)) {
        $source = "$data/tmp/$Name.def"
        Invoke-Compiler "$($paths.zig)/zig.exe" cc --target=x86_64-windows-gnu '-E' '-P' -w -x c `
            -I "$definitions/def-include" "$definitions/lib-common/$Name.def.in" -o $source
    }
    Invoke-Compiler "$($paths.zig)/zig.exe" dlltool -m i386:x86-64 -d $source -l $library
}

# "<hash>  <path>" for every program and library under a folder.
function Get-ToolFiles([string] $Folder) {
    Get-ChildItem -LiteralPath $Folder -Recurse -File |
        Where-Object Extension -in '.exe','.dll','.a','.lib','.o','.rlib' |
        ForEach-Object {
            $path = [IO.Path]::GetRelativePath($Folder, $_.FullName).Replace('\', '/')
            "$((Get-FileHash -LiteralPath $_.FullName).Hash)  $path"
        } | Sort-Object -CaseSensitive
}

# The first line names the pins that produced the files.
function Write-ToolRecord([string] $Folder, [string] $Pins) {
    [IO.File]::WriteAllLines("$Folder/.record", [string[]](@($Pins) + @(Get-ToolFiles $Folder)))
}

# One line for each difference between a folder and its record. No output means it is intact.
function Compare-ToolRecord([string] $Folder, [string] $Pins) {
    if (!(Test-Path -LiteralPath $Folder)) { return "missing folder $Folder" }
    if (!(Test-Path -LiteralPath "$Folder/.record")) { return "no file record in $Folder" }
    $recorded = [IO.File]::ReadAllLines("$Folder/.record")
    if ($recorded[0] -cne $Pins) { return "$Folder was installed from other pins" }
    $before = @{}
    foreach ($line in $recorded | Select-Object -Skip 1) { $before[$line.Substring(66)] = $line.Substring(0, 64) }
    foreach ($line in Get-ToolFiles $Folder) {
        $path = $line.Substring(66)
        if (!$before.ContainsKey($path)) { "unexpected file $Folder/$path" }
        elseif ($before[$path] -cne $line.Substring(0, 64)) { "changed file $Folder/$path" }
        $before.Remove($path)
    }
    foreach ($path in $before.Keys) { "missing file $Folder/$path" }
}

function Get-RustPins {
    $hashes = $pin.Components.Keys | Sort-Object | ForEach-Object { "$_=$($pin.Components[$_])" }
    "$($pin.Version)-$($pin.Target) $($hashes -join ' ') $($pin.ImportLibraries -join ' ') $($packages.zig.Hash)"
}

function Get-ShimPins {
    "$($pin.Version)-$($pin.Target) $((Get-FileHash -LiteralPath "$PSScriptRoot/zig.rs").Hash)"
}

# Every difference between the installed toolchain and what setup recorded.
function Get-ToolchainFindings {
    Compare-ToolRecord $rust (Get-RustPins)
    Compare-ToolRecord "$data/tools/bin" (Get-ShimPins)
}
