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
        if (!$directory.Size) { continue }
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

# A library Windows brings itself: an API set, or a system file signed as part of Windows. Installers
# put other libraries in the system folder too, and those are missing on another PC.
function Test-WindowsLibrary([string] $Name) {
    if ($Name -match '^(api|ext)-ms-win-') { return $true }
    $path = "$([Environment]::SystemDirectory)/$Name"
    return (Test-Path -LiteralPath $path -PathType Leaf) -and (Get-AuthenticodeSignature -LiteralPath $path).IsOSBinary
}

# Rejected libraries, and any other that is neither part of Windows nor beside the program. Reads files
# only: starting a program without one of its libraries makes Windows open a dialog.
function Get-LibraryFindings([string] $Path, [string[]] $Imports, [hashtable] $Seen) {
    $file = [IO.Path]::GetFileName($Path)
    foreach ($library in $Imports) {
        if ($library -match $names.Libraries) { "program: $file imports $library"; continue }
        if (Test-WindowsLibrary $library) { continue }
        $beside = Join-Path (Split-Path -Parent $Path) $library
        if (!(Test-Path -LiteralPath $beside -PathType Leaf)) { "program: $file lacks $library beside it"; continue }
        if ($Seen[$library]) { continue }
        $Seen[$library] = $true
        # A dynamically linked build puts the engine in our own library, which follows every rule.
        if ($library -match '^bevy_dylib') { Get-ProgramFindings $beside $Seen; continue }
        $reader = [Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($beside))
        try { $needed = @(Get-ProgramImports $reader) } finally { $reader.Dispose() }
        Get-LibraryFindings $beside $needed $Seen
    }
}

# GNU or Microsoft runtimes, unshipped LLVM runtimes, missing libraries, another C runtime, lost memory protections and another stack size.
function Get-ProgramFindings([string] $Path, [hashtable] $Seen = @{}) {
    $reader = [Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($Path))
    try {
        $file = [IO.Path]::GetFileName($Path)
        $imports = @(Get-ProgramImports $reader)
        Get-LibraryFindings $Path $imports $Seen
        if (!($imports -match $names.Runtime)) { "program: $file does not import the Universal C Runtime" }
        # Address randomization, high-entropy addresses and no-execute.
        $flags = [int]$reader.PEHeaders.PEHeader.DllCharacteristics
        if (($flags -band 0x160) -ne 0x160) { "program: $file has header flags 0x$($flags.ToString('x'))" }
        # The 8 MiB from .cargo/config.toml. The linker's own default is 1 MiB.
        $stack = $reader.PEHeaders.PEHeader.SizeOfStackReserve
        if ($stack -ne 0x800000) { "program: $file reserves a 0x$($stack.ToString('x')) byte stack" }
    } finally { $reader.Dispose() }
}
