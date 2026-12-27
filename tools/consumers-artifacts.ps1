#Requires -Version 7.2
# R0 checks on built files. A named result hashes this file, so a change here stales it.

# A hung guest or program fails its check instead of stalling the run.
$programSeconds = 600

# One program call under that limit, through Invoke-Bounded from workspace.ps1.
function Invoke-Captured([string] $Executable, [string[]] $Arguments, [int] $Seconds = $programSeconds) {
    $compilerLog = [IO.Path]::GetTempFileName()
    $receipt = $null
    try {
        $failure = $null
        try { Invoke-Bounded $Seconds $Executable $Arguments | Out-Null } catch { $failure = $_.Exception.Message }
        # The first line of the log is the command itself.
        $output = @(Get-Content -LiteralPath $compilerLog | Select-Object -Skip 1)
        return @{ Failure = $failure; Output = $output }
    } finally { Remove-Item -LiteralPath $compilerLog -Force }
}

# A nonzero exit counts as a refusal only with the expected message.
function Test-Refusal([string] $Name, [string] $Message, [string] $Executable, [string[]] $Arguments,
    [int] $Seconds = $programSeconds) {
    $run = Invoke-Captured $Executable $Arguments $Seconds
    $output = ($run.Output | Out-String).Trim()
    if (!$run.Failure) { "consumers: $Name was accepted" }
    elseif ($run.Failure.Contains('did not finish within') -or !$output.Contains($Message, [StringComparison]::Ordinal)) {
        "consumers: $Name failed for another reason: $($output ? $output : $run.Failure)"
    }
}

# Export names of a core Wasm module, read from its export section.
function Get-WasmExports([byte[]] $Bytes) {
    if ($Bytes.Length -lt 8 -or [Text.Encoding]::ASCII.GetString($Bytes, 0, 4) -cne "`0asm") {
        throw 'consumers: not a Wasm module'
    }
    $position = @{ At = 8 }
    $readNumber = {
        $value = [long]0
        for ($shift = 0; $shift -le 28; $shift += 7) {
            if ($position.At -ge $Bytes.Length) { break }
            $byte = $Bytes[$position.At++]
            $value = $value -bor ([long]($byte -band 127) -shl $shift)
            if ($byte -lt 128) { return $value }
        }
        throw 'consumers: broken number in Wasm module'
    }
    while ($position.At -lt $Bytes.Length) {
        $id = $Bytes[$position.At++]
        $length = & $readNumber
        if ($length -gt $Bytes.Length - $position.At) { throw 'consumers: truncated Wasm section' }
        $end = $position.At + $length
        if ($id -eq 7) {
            for ($left = & $readNumber; $left -gt 0; $left--) {
                $size = & $readNumber
                [Text.Encoding]::UTF8.GetString($Bytes, $position.At, $size)
                $position.At += $size + 1
                $null = & $readNumber
            }
        }
        $position.At = $end
    }
}

# The whole export list of a built module must be the frozen one for its profile.
function Compare-BuiltExports([string] $Name, [byte[]] $Bytes, [string] $Profile, [hashtable] $List) {
    $found = @(Get-WasmExports $Bytes | Sort-Object -CaseSensitive)
    $expected = @($List.Names.Exports[$Profile] | Sort-Object -CaseSensitive)
    if (($found -join ',') -cne ($expected -join ',')) { "consumers: $Name exports $($found -join ', ')" }
}

# No module or runtime may hold the folder it was built in. Strings are read as bytes and as
# UTF-16 at both alignments. A drive path needs a second separator or a file extension, so that
# chance bytes in compressed data do not count.
# Besides the path shapes, the real checkout and profile folders are searched for as written,
# with either slash, doubled backslashes or in the MSYS forms of the drive.
# Limits, not found: //server/share, /tmp, a short name such as D:\DEVELO~1, a drive-relative
# D:folder, a flag joined to a path (-I/home/...) outside those two folders, doubly escaped or
# JSON forms and percent-encoded paths. A large compressed file can be reported by chance.
function Test-BuildPaths([string] $Name, [byte[]] $Bytes,
    [string[]] $Folders = @((Split-Path -Parent $PSScriptRoot), $env:USERPROFILE)) {
    $segment = '[^\x00-\x1f\x7f\\/:*?"<>|]'
    # The rest of the path, for the finding.
    $tail = '[^\x00-\x1f\x7f:*?"<>|]{0,200}'
    $literal = foreach ($folder in $Folders | Where-Object { $_ }) {
        $parts = @($folder.TrimEnd([char[]]'\/') -split '[\\/]+' | ForEach-Object { [regex]::Escape($_) })
        # Git Bash and Cygwin write the drive D: as /d or /cygdrive/d, WSL as /mnt/d. A compiler
        # flag -I or -L may be joined to the front.
        if ($parts[0] -match '^([A-Za-z]):$') {
            $parts[0] = "(?:$($parts[0])|(?:(?<![A-Za-z0-9._\-])|(?<=(?<![A-Za-z0-9._\-])-[IL]))/(?:cygdrive/|mnt/)?$($Matches[1]))"
        }
        "(?i:$($parts -join '[\\/]{1,2}'))$tail"
    }
    $pattern = @(
        $literal
        "\\\\\?\\UNC\\$segment{1,255}\\$segment{1,255}$tail"
        "(?<![A-Za-z0-9])[A-Za-z]:[\\/]{1,2}(?:$segment{1,255}[\\/]|$segment{1,255}\.[A-Za-z0-9]{1,8}(?![A-Za-z0-9]))$tail"
        "\\\\[A-Za-z0-9._\-]{2,}\\[A-Za-z0-9`$._\-]{2,}$tail"
        "(?<![A-Za-z0-9._\-])/(?:(?:home|Users|[A-Za-z]/Users)/$segment{1,255}/|root/$segment|mnt/[A-Za-z]/)$tail"
    ) -join '|'
    $views = @([Text.Encoding]::Latin1.GetString($Bytes), [Text.Encoding]::Unicode.GetString($Bytes))
    if ($Bytes.Length -gt 1) { $views += [Text.Encoding]::Unicode.GetString($Bytes, 1, $Bytes.Length - 1) }
    $found = foreach ($view in $views) { foreach ($match in [regex]::Matches($view, $pattern)) { $match.Value } }
    foreach ($value in ($found | Sort-Object -Unique -CaseSensitive)) {
        "consumers: $Name holds a build path $($value.Substring(0, [math]::Min(200, $value.Length)))"
    }
}

# One damaged copy of a module. Rename changes every occurrence of a length-prefixed name, so
# only names in the import and export sections match.
function New-BadModule([byte[]] $Bytes, [hashtable] $Bad) {
    if ($Bad.Drop) { return , [byte[]]$Bytes[0..($Bytes.Length - 1 - $Bad.Drop)] }
    $copy = [byte[]]$Bytes.Clone()
    if ($Bad.Offset) { $copy[$Bad.Offset] = $copy[$Bad.Offset] -bxor 0xFF }
    elseif ($Bad.FromEnd) { $copy[$copy.Length - $Bad.FromEnd] = $copy[$copy.Length - $Bad.FromEnd] -bxor 0xFF }
    else {
        $symbol = (Get-ConsumerList).Names.Symbol
        $old = $Bad.Old.Replace('{Symbol}', $symbol)
        $new = $Bad.New.Replace('{Symbol}', $symbol)
        if ($old.Length -ne $new.Length) { throw "consumers: $($Bad.Id) changes a length" }
        # Latin-1 maps every byte to one character, so offsets stay the same.
        $latin = [Text.Encoding]::Latin1
        $text = $latin.GetString($copy)
        $prefixed = "$([char]$old.Length)$old"
        if (!$text.Contains($prefixed, [StringComparison]::Ordinal)) { throw "consumers: $($Bad.Id) found no name $old" }
        $copy = $latin.GetBytes($text.Replace($prefixed, "$([char]$new.Length)$new", [StringComparison]::Ordinal))
    }
    return , $copy
}

# A rewritten packer must reproduce the old bytes, held only as a frozen SHA-256.
function Compare-Artifact([string] $Built, [string] $Sha256) {
    $name = [IO.Path]::GetFileName($Built)
    if ($Sha256 -cnotmatch '^[0-9A-F]{64}$') { return "consumers: no frozen reference hash for $name" }
    if (!(Test-Path -LiteralPath $Built -PathType Leaf)) { return "consumers: missing artifact $name" }
    if ((Get-FileHash -LiteralPath $Built).Hash -cne $Sha256) { "consumers: $name differs from its reference" }
}
