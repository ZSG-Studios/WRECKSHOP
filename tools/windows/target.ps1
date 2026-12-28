# Findings that show a GNU or Microsoft toolchain still in use. No output means none was found.
$names = Import-PowerShellDataFile "$PSScriptRoot/gnu-names.psd1"

# Rejected names in tracked and new source files, and kept names that no longer apply.
function Get-SourceFindings([string] $Tree, [string[]] $Files) {
    $kept = @{}
    foreach ($entry in $names.Kept) { $kept["$($entry.Path): $($entry.Line)"] = 0 }
    foreach ($file in $Files) {
        if ($names.Unread | Where-Object { $file -clike $_ }) { continue }
        $path = "$Tree/$file"
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $number = 0
        foreach ($line in [IO.File]::ReadLines($path)) {
            $number++
            if ($line -notmatch $names.Rejected) { continue }
            $key = "${file}: $($line.Trim())"
            if ($kept.ContainsKey($key)) { $kept[$key]++ } else { "source: ${file}:$number $($line.Trim())" }
        }
    }
    foreach ($key in $kept.Keys) {
        if ($kept[$key] -ne 1) { "source: kept name found $($kept[$key]) times, $key" }
    }
}

# A leftover toolchain folder, shim or archive, or a target setting inside the workspace environment.
function Get-InstallFindings([string] $Data, [string[]] $Settings) {
    foreach ($folder in 'tools/rust', 'tools/bin', 'cache/downloads') {
        foreach ($item in Get-ChildItem -LiteralPath "$Data/$folder" -Force) {
            $name = $item.Name -replace '^rust-mingw-'
            if ($name -match $names.Rejected) { "install: $folder/$($item.Name)" }
        }
    }
    foreach ($name in $Settings) { if ($name -match $names.Rejected) { "setting: $name" } }
}

# Lines from `cargo tree --prefix none` for the pinned target.
function Get-GraphFindings([string[]] $Tree) {
    $resolved = @($Tree | ForEach-Object { ($_ -split ' ')[0] } | Select-Object -Unique)
    if ('windows_x86_64_gnullvm' -cnotin $resolved) { 'graph: windows_x86_64_gnullvm is not resolved' }
    foreach ($name in $names.Packages) { if ($name -cin $resolved) { "graph: $name" } }
}

# Linker arguments that .cargo/config.toml must pass for the pinned target: the stack, and no settings from LINK.
function Get-LinkerFindings([string] $Tree) {
    $text = [IO.File]::ReadAllText("$Tree/.cargo/config.toml")
    $section = [regex]::Match($text, "(?m)^\[target\.$($pin.Target)\]\s*$[^\[]*?^rustflags = (\[.*\])")
    $flags = if ($section.Success) { ($section.Groups[1].Value | ConvertFrom-Json) -join ' ' }
    foreach ($argument in '--stack=8388608', '-Xlink=-lldignoreenv') {
        if (" $flags ".IndexOf(" -C link-arg=$argument ") -lt 0) { "linker: .cargo/config.toml lacks $argument" }
    }
}

# Library names from the import table, then from the delay-import table.
function Get-ProgramImports([Reflection.PortableExecutable.PEReader] $Reader) {
    $header = $Reader.PEHeaders.PEHeader
    foreach ($table in @($header.ImportTableDirectory, 5, 3), @($header.DelayImportTableDirectory, 8, 1)) {
        $directory, $fields, $nameField = $table
        # Windows goes by the address, whatever the size says.
        if (!$directory.RelativeVirtualAddress) { continue }
        $entries = $Reader.GetSectionData($directory.RelativeVirtualAddress).GetReader()
        while ($true) {
            $entry = 1..$fields | ForEach-Object { $entries.ReadInt32() }
            if (!$entry[$nameField]) { break }
            $text = $Reader.GetSectionData($entry[$nameField]).GetReader()
            $name = while ($byte = $text.ReadByte()) { [char]$byte }
            -join $name
        }
    }
}

# What the checks need from a program or library. Nothing for a file that Windows would refuse to load:
# no program header, a section that is cut off, or an import table outside the file.
function Read-Program([string] $Path) {
    $stream = [IO.File]::OpenRead($Path)
    $reader = [Reflection.PortableExecutable.PEReader]::new($stream)
    try {
        $headers = $reader.PEHeaders
        if (!$headers.PEHeader) { return }
        foreach ($section in $headers.SectionHeaders) {
            if ([long]$section.PointerToRawData + $section.SizeOfRawData -gt $stream.Length) { return }
        }
        @{
            Machine = $headers.CoffHeader.Machine
            Flags = [int]$headers.PEHeader.DllCharacteristics
            Stack = $headers.PEHeader.SizeOfStackReserve
            Imports = @(Get-ProgramImports $reader)
        }
    } catch [BadImageFormatException], [ArgumentOutOfRangeException] { return } finally { $reader.Dispose() }
}

# A library Windows brings itself: an API set, or a system file signed as part of Windows. Installers
# put other libraries in the system folder too, and those are missing on another PC.
function Test-WindowsLibrary([string] $Name) {
    if ($Name -match '^(api|ext)-ms-win-') { return $true }
    $path = "$([Environment]::SystemDirectory)/$Name"
    return (Test-Path -LiteralPath $path -PathType Leaf) -and (Get-AuthenticodeSignature -LiteralPath $path).IsOSBinary
}

# Why a library may not be beside a program, or nothing. We know three, and each must equal the file it came from.
function Get-SourceFinding([string] $Path) {
    $name = Split-Path -Leaf $Path
    $hashes = if ($name -match '^std-[0-9a-f]+\.dll$') {
        # Rust's own, by the toolchain's record. The installed file could have changed since.
        Get-Content -LiteralPath "$rust/.record" -ErrorAction Ignore |
            Where-Object { $_ -like "*  lib/rustlib/$($pin.Target)/lib/$name" } | ForEach-Object { $_.Substring(0, 64) }
    } elseif ($name -eq 'steam_api64.dll') {
        $version = [regex]::Match([IO.File]::ReadAllText("$root/Cargo.lock"), 'name = "steamworks-sys"\r?\nversion = "([^"]+)"').Groups[1].Value
        Get-ChildItem -Path "$data/cache/cargo/registry/src/*/steamworks-sys-$version/lib/steam/redistributable_bin/win64/$name" -ErrorAction Ignore |
            Get-FileHash | ForEach-Object Hash
    } elseif ($name -eq 'bevy_dylib.dll') {
        # The engine, which Cargo copies from its output below the program's folder.
        Get-ChildItem -Path "$(Split-Path -Parent $Path)/build/bevy_dylib/*/out/$name" -ErrorAction Ignore | Get-FileHash | ForEach-Object Hash
    } else { return "program: $name is none of our libraries" }
    if ((Get-FileHash -LiteralPath $Path).Hash -cnotin $hashes) { "program: $name differs from its source" }
}

# Rejected libraries, any other that is neither beside the program nor part of Windows, and files beside it that
# Windows would refuse. The file beside the program comes first, since Windows prefers it for many of its own names.
# Reads files only: starting a program without one of its libraries makes Windows open a dialog.
function Get-LibraryFindings([string] $Path, [hashtable] $Program, [hashtable] $Seen) {
    $file = [IO.Path]::GetFileName($Path)
    foreach ($library in $Program.Imports) {
        if ($library -match $names.Libraries) { "program: $file imports $library"; continue }
        $beside = Join-Path (Split-Path -Parent $Path) $library
        if (!(Test-Path -LiteralPath $beside -PathType Leaf)) {
            if (!(Test-WindowsLibrary $library)) { "program: $file lacks $library beside it" }
            continue
        }
        if ($Seen[$library]) { continue }
        $Seen[$library] = $true
        Get-SourceFinding $beside
        $own = Read-Program $beside
        if (!$own) { "program: $library is damaged or no Windows program"; continue }
        if ($own.Machine -ne $Program.Machine) { "program: $library is built for $($own.Machine), $file for $($Program.Machine)"; continue }
        # A dynamically linked build puts the engine in our own library, which follows every rule.
        if ($library -match '^bevy_dylib') { Get-ProgramFindings $beside $Seen } else { Get-LibraryFindings $beside $own $Seen }
    }
}

# GNU or Microsoft runtimes, unshipped LLVM runtimes, missing, unusable or unknown libraries, another C runtime,
# lost memory protections and another stack size.
function Get-ProgramFindings([string] $Path, [hashtable] $Seen) {
    $file = [IO.Path]::GetFileName($Path)
    $first = !$Seen
    if ($first) { $Seen = @{} }
    $program = Read-Program $Path
    if (!$program) { return "program: $file is damaged or no Windows program" }
    Get-LibraryFindings $Path $program $Seen
    if (!($program.Imports -match $names.Runtime)) { "program: $file does not import the Universal C Runtime" }
    # Address randomization, high-entropy addresses and no-execute.
    if (($program.Flags -band 0x160) -ne 0x160) { "program: $file has header flags 0x$($program.Flags.ToString('x'))" }
    # The 8 MiB from .cargo/config.toml. The linker's own default is 1 MiB.
    if ($program.Stack -ne 0x800000) { "program: $file reserves a 0x$($program.Stack.ToString('x')) byte stack" }
    if (!$first) { return }
    # The program can also load a library by name while it runs, and <program>.local makes Windows look there first.
    foreach ($item in Get-ChildItem -LiteralPath (Split-Path -Parent $Path) -Force) {
        if ($item.Name -like '*.local') { "program: $($item.Name) can replace a program's libraries" }
        elseif ($item.Name -like '*.dll' -and !$item.PSIsContainer -and !$Seen[$item.Name]) { Get-SourceFinding $item.FullName }
    }
}
