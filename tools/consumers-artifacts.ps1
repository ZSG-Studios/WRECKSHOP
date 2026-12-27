#Requires -Version 7.2
# R0 checks on built files. A named result hashes this file, so a change here stales it.

# A nonzero exit counts as a refusal only with the expected message.
function Test-Refusal([string] $Name, [string] $Message, [string] $Executable, [string[]] $Arguments) {
    $output = (& $Executable @Arguments 2>&1 | Out-String)
    if (!$LASTEXITCODE) { "consumers: $Name was accepted" }
    elseif (!$output.Contains($Message, [StringComparison]::Ordinal)) { "consumers: $Name failed for another reason: $($output.Trim())" }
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
