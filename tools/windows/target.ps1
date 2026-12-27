# Findings that show a GNU or Microsoft toolchain still in use. No output means none was found.
$names = Import-PowerShellDataFile "$PSScriptRoot/gnu-names.psd1"

# Rejected names in tracked and new source files, and kept names that no longer apply.
function Get-SourceFindings([string] $Tree, [string[]] $Files) {
    $kept = @{}
    foreach ($entry in $names.Kept) { $kept["$($entry.Path): $($entry.Line)"] = 0 }
    foreach ($file in $Files) {
        if ($names.Unread | Where-Object { $file -ceq $_ -or ($_.EndsWith('/') -and $file.StartsWith($_)) }) { continue }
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

# A leftover toolchain folder, or a target setting inside the workspace environment.
function Get-InstallFindings([string] $Tools, [string[]] $Settings) {
    foreach ($folder in Get-ChildItem -Path "$Tools/rust/*" -Directory) {
        if ($folder.Name -match $names.Rejected) { "install: $($folder.Name)" }
    }
    foreach ($file in Get-ChildItem -Path "$Tools/bin/*" -File) {
        if ($file.Name -match $names.Rejected) { "install: bin/$($file.Name)" }
    }
    foreach ($name in $Settings) { if ($name -match $names.Rejected) { "setting: $name" } }
}

# Lines from `cargo tree --prefix none` for the pinned target.
function Get-GraphFindings([string[]] $Tree) {
    $resolved = @($Tree | ForEach-Object { ($_ -split ' ')[0] } | Select-Object -Unique)
    if ('windows_x86_64_gnullvm' -cnotin $resolved) { 'graph: windows_x86_64_gnullvm is not resolved' }
    foreach ($name in $names.Packages) { if ($name -cin $resolved) { "graph: $name" } }
}

function Get-ProgramImports([Reflection.PortableExecutable.PEReader] $Reader) {
    $imports = $Reader.PEHeaders.PEHeader.ImportTableDirectory
    if (!$imports.Size) { return }
    $table = $Reader.GetSectionData($imports.RelativeVirtualAddress).GetReader()
    while ($true) {
        $entry = 1..5 | ForEach-Object { $table.ReadInt32() }
        if (!$entry[3]) { return }
        $text = $Reader.GetSectionData($entry[3]).GetReader()
        $name = while ($byte = $text.ReadByte()) { [char]$byte }
        -join $name
    }
}

# GNU or Microsoft C++ runtimes, unshipped LLVM runtimes and lost memory protections.
function Get-ProgramFindings([string] $Path) {
    $reader = [Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($Path))
    try {
        $file = [IO.Path]::GetFileName($Path)
        $imports = @(Get-ProgramImports $reader)
        if (!$imports) { "program: $file has no imports" }
        foreach ($library in $imports) { if ($library -match $names.Libraries) { "program: $file imports $library" } }
        # Address randomization, high-entropy addresses and no-execute.
        $flags = [int]$reader.PEHeaders.PEHeader.DllCharacteristics
        if (($flags -band 0x160) -ne 0x160) { "program: $file has header flags 0x$($flags.ToString('x'))" }
    } finally { $reader.Dispose() }
}
