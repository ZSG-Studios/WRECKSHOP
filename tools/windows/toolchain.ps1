# Import libraries, and installation and file records for every pinned tool.

# Make lib<name>.a from the pinned Zig's own definition of that Windows library.
function New-ImportLibrary([string] $Name, [string] $Destination) {
    $library = "$Destination/lib$Name.a"
    if (Test-Path -LiteralPath $library) { throw "rust-mingw already carries lib$Name.a. Remove $Name from rust.psd1." }
    $definitions = "$($paths.zig)/lib/libc/mingw"
    $source = "$definitions/lib-common/$Name.def"
    if (!(Test-Path -LiteralPath $source)) {
        $source = "$data/tmp/$Name.def"
        # Quoted flags stay out of Invoke-Compiler's own parameters.
        Invoke-Compiler "$($paths.zig)/zig.exe" cc --target=x86_64-windows-gnu '-E' '-P' -w -x c `
            -I "$definitions/def-include" "$definitions/lib-common/$Name.def.in" -o $source
    }
    Invoke-Compiler "$($paths.zig)/zig.exe" dlltool -m i386:x86-64 -d $source -l $library
}

# .NET's own methods, so that its threads can call them without PowerShell.
$readFile = [Delegate]::CreateDelegate([Func[string, byte[]]], [IO.File].GetMethod('ReadAllBytes', [type[]]@([string])))
$hashBytes = [Delegate]::CreateDelegate([Func[byte[], byte[]]], [Security.Cryptography.SHA256].GetMethod('HashData', [type[]]@([byte[]])))
# The hash of every file under a folder, or under some parts of it, hidden ones included.
# A link maps to 'link' and is not entered.
function Get-ToolFiles([string] $Folder, [string[]] $Parts) {
    $files = @{}
    $items = @(Get-Item -LiteralPath $Folder -Force)
    if (!$Parts) { $items += @(Get-ChildItem -LiteralPath $Folder -Recurse -Force) }
    foreach ($part in $Parts) {
        # The folders on the way to a part can be links too.
        $path = $Folder
        foreach ($name in $part.Split('/')) {
            $path = "$path/$name"
            if (Test-Path -LiteralPath $path) { $items += Get-Item -LiteralPath $path -Force }
        }
        if (Test-Path -LiteralPath $path) { $items += @(Get-ChildItem -LiteralPath $path -Recurse -Force) }
    }
    $read = [Collections.Generic.List[string]]::new()
    foreach ($item in $items) {
        $path = [IO.Path]::GetRelativePath($Folder, $item.FullName).Replace('\', '/')
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { $files[$path] = 'link' }
        elseif (!$item.PSIsContainer -and $path -ne '.record') { $read.Add($item.FullName) }
    }
    # Windows can take milliseconds to open a file it has not opened lately, so four threads read them all.
    $threads = [Linq.ParallelEnumerable]::AsParallel([Collections.Concurrent.Partitioner]::Create($read, $true))
    $threads = [Linq.ParallelEnumerable]::WithDegreeOfParallelism([Linq.ParallelEnumerable]::AsOrdered($threads), 4)
    $hashes = [Linq.ParallelEnumerable]::ToArray([Linq.ParallelEnumerable]::Select([Linq.ParallelEnumerable]::Select($threads, $readFile), $hashBytes))
    for ($index = 0; $index -lt $read.Count; $index++) {
        $files[[IO.Path]::GetRelativePath($Folder, $read[$index]).Replace('\', '/')] = [Convert]::ToHexString($hashes[$index])
    }
    return $files
}

# The first line names the pins that produced the files. Each other line is "<hash>  <path>".
function Write-ToolRecord([string] $Folder, [string] $Pins) {
    $files = Get-ToolFiles $Folder
    $paths = @($files.Keys | Sort-Object)
    foreach ($path in $paths) { if ($files[$path] -eq 'link') { throw "refused link $Folder/$path" } }
    [IO.File]::WriteAllLines("$Folder/.record", [string[]](@($Pins) + @($paths | ForEach-Object { "$($files[$_])  $_" })))
}

# One line for each difference between a folder, or some parts of it, and its record. No output means it is intact.
function Compare-ToolRecord([string] $Folder, [string] $Pins, [string[]] $Parts) {
    if (!(Test-Path -LiteralPath $Folder)) { return "missing folder $Folder" }
    if (!(Test-Path -LiteralPath "$Folder/.record")) { return "no file record in $Folder" }
    $recorded = [IO.File]::ReadAllLines("$Folder/.record")
    if ($recorded[0] -cne $Pins) { return "$Folder was installed from other pins" }
    $before = @{}
    foreach ($line in $recorded | Select-Object -Skip 1) {
        $path = $line.Substring(66)
        if (!$Parts -or ($Parts | Where-Object { $path.StartsWith("$_/") })) { $before[$path] = $line.Substring(0, 64) }
    }
    $files = Get-ToolFiles $Folder $Parts
    foreach ($path in $files.Keys) {
        if ($files[$path] -eq 'link') { "refused link $Folder/$path" }
        elseif (!$before.ContainsKey($path)) { "unexpected file $Folder/$path" }
        elseif ($before[$path] -cne $files[$path]) { "changed file $Folder/$path" }
    }
    foreach ($path in $before.Keys) { if (!$files.ContainsKey($path)) { "missing file $Folder/$path" } }
}

# Every pinned tool installs through here. A folder under its final name is complete and recorded.
# Any difference is printed and the folder replaced. A failed install keeps the previous folder.
function Install-ToolFolder([string] $Folder, [string] $Pins, [scriptblock] $Install) {
    $findings = @(Compare-ToolRecord $Folder $Pins)
    if (!$findings) { return }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Folder))
    # Only a writer needs the lock. Never clear another installation's partial or backup.
    $writer = [IO.FileStream]::new("$Folder.install", [IO.FileMode]::CreateNew, [IO.FileAccess]::Write,
        [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
    try {
        $findings = @(Compare-ToolRecord $Folder $Pins)
        if (!$findings) { return }
        $findings | Select-Object -First 20 | Out-Host
        if ($findings.Count -gt 20) { Write-Host "$($findings.Count - 20) more differences in $Folder" }
        $stem = if ($null -ne $validationSlot) { $Folder } else { "$Folder.$([guid]::NewGuid().ToString('N'))" }
        $partial = "$stem.partial"
        $replaced = "$stem.replaced"
        if ((Test-Path -LiteralPath $partial) -or (Test-Path -LiteralPath $replaced)) {
            throw "Unfinished tool installation at $stem"
        }
        [void][IO.Directory]::CreateDirectory($partial)
        & $Install $partial
        Write-ToolRecord $partial $Pins
        $previous = Test-Path -LiteralPath $Folder
        if ($previous) { [IO.Directory]::Move($Folder, $replaced) }
        try { [IO.Directory]::Move($partial, $Folder) }
        catch {
            if ($previous -and !(Test-Path -LiteralPath $Folder)) { [IO.Directory]::Move($replaced, $Folder) }
            throw
        }
        if ($previous) { Remove-Item -LiteralPath $replaced -Recurse -Force }
    } finally {
        $writer.Dispose()
    }
}

function Install-ToolPackage([string] $Name) {
    $package = $toolPackages[$Name]
    Install-ToolFolder $paths[$Name] (Get-PackagePins $Name) {
        param($destination)
        Install-ToolArchive $Name $package.Url $package.Hash $destination $package.Probe $package.Strip -FileName $package.FileName
    }
}

function Get-PackagePins([string] $Name) { "$($toolPackages[$Name].Hash) $($toolPackages[$Name].Strip)" }

function Get-RustPins {
    $hashes = $pin.Components.Keys | Sort-Object | ForEach-Object { "$_=$($pin.Components[$_])" }
    "$($pin.Version)-$($pin.Target) $($hashes -join ' ') $($pin.ImportLibraries -join ' ') $($toolPackages.zig.Hash)"
}

function Get-ShimPins {
    "$($pin.Version)-$($pin.Target) $((Get-FileHash -LiteralPath "$PSScriptRoot/zig.rs").Hash)"
}

# Before any of these programs starts: a copy or link under the right name is not the recorded one.
# This reads the compiler, the linker and the C wrappers. doctor and target read every file.
function Assert-RecordedCompiler {
    $findings = @(Compare-ToolRecord $rust (Get-RustPins) 'bin', "lib/rustlib/$($pin.Target)/bin") +
        @(Compare-ToolRecord "$data/tools/bin" (Get-ShimPins))
    if ($findings) { throw "Nothing was started. The Rust toolchain differs from what setup recorded: $($findings -join '; ')" }
}

# Every difference between the installed tools and what setup recorded.
function Get-ToolchainFindings {
    Compare-ToolRecord $rust (Get-RustPins)
    Compare-ToolRecord "$data/tools/bin" (Get-ShimPins)
    foreach ($name in $toolPackages.Keys | Sort-Object) { Compare-ToolRecord $paths[$name] (Get-PackagePins $name) }
}
