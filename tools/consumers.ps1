#Requires -Version 7.2
# R0: compares the checkout with the frozen list in tools/tests/consumers.psd1.
. "$PSScriptRoot/discovery.ps1"

# Consumer and adapter rows the plan requires. Removing one from the list must fail.
$requiredConsumers = 1..16 | ForEach-Object { 'C{0:D2}' -f $_ }
$requiredScenarios = 'identity', 'impairment', 'rejoin'

function Get-ConsumerList([string] $Path = "$PSScriptRoot/tests/consumers.psd1") {
    return Import-PowerShellDataFile -LiteralPath $Path
}

function Get-CheckoutFiles([string] $Root) {
    $encoding = [Console]::OutputEncoding
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    try {
        $text = @(git -C $Root ls-files -z --cached --others --exclude-standard -- . ':!engine' ':!LICENSES') -join "`n"
        if ($LASTEXITCODE) { throw "consumers: git ls-files failed in $Root" }
    } finally { [Console]::OutputEncoding = $encoding }
    $text.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries) |
        Where-Object { Test-Path -LiteralPath "$Root/$_" -PathType Leaf }
}

function Test-Covered([string] $File, [object[]] $Rows) {
    foreach ($row in $Rows) {
        if ($row.Path.EndsWith('/') ? $File.StartsWith($row.Path, [StringComparison]::Ordinal) : $File -ceq $row.Path) {
            return $true
        }
    }
    return $false
}

function Test-Consumers([string] $Root, [hashtable] $List, [hashtable] $Inventory, [string[]] $Files) {
    foreach ($id in $requiredConsumers) {
        if ($id -cnotin $List.Consumers.Id) { "consumers: missing required consumer $id" }
    }
    foreach ($group in @($List.Consumers.Path) + @($List.Consumers.Id) | Group-Object -CaseSensitive | Where-Object Count -gt 1) {
        "consumers: duplicate consumer $($group.Name)"
    }
    foreach ($row in $List.Consumers) {
        if ($row.Disposition -cnotin 'keep', 'migrate', 'rename' -or !$row.Note) {
            "consumers: no disposition for $($row.Path)"
        }
        if (!(Test-Path -LiteralPath "$Root/$($row.Path)")) { "consumers: listed path is gone: $($row.Path)" }
        elseif ($row.Holds -and (Get-Content -LiteralPath "$Root/$($row.Path)" -Raw) -cnotmatch [regex]::Escape($row.Holds)) {
            "consumers: $($row.Path) no longer holds $($row.Holds)"
        }
    }
    $owned = @($Inventory.Packages) + @($Inventory.Experiences) | Where-Object State -eq 'current' |
        ForEach-Object { @{ Path = "$($_.Path)/" } }
    $rows = @($List.Consumers) + @($List.Adapters) + @($List.Excluded) + @($owned)
    foreach ($file in $Files) {
        if ((Get-Content -LiteralPath "$Root/$file" -Raw) -match $List.Names.Search -and !(Test-Covered $file $rows)) {
            "consumers: unlisted consumer $file"
        }
    }
}

function Test-Adapters([string] $Root, [hashtable] $List, [string[]] $Files) {
    foreach ($file in $Files) {
        if ($List.AdapterFolders.Where({ $file.StartsWith("$_/", [StringComparison]::Ordinal) }) -and
            $file -cnotin $List.Adapters.Path) { "consumers: no adapter decision for $file" }
    }
    foreach ($row in $List.Adapters) {
        $exists = Test-Path -LiteralPath "$Root/$($row.Path)" -PathType Leaf
        if ($row.Part -and $exists) {
            $exists = (Get-Content -LiteralPath "$Root/$($row.Path)" -Raw) -cmatch "function $([regex]::Escape($row.Part))\b"
        }
        $name = $row.Part ? "$($row.Path) $($row.Part)" : $row.Path
        switch -CaseSensitive ($row.Decision) {
            'shim' { if (!$row.Api) { "consumers: shim names no API: $name" }; if (!$exists) { "consumers: adapter is gone: $name" } }
            'keep' { if (!$row.Reason) { "consumers: kept without a reason: $name" }; if (!$exists) { "consumers: adapter is gone: $name" } }
            'rewrite' {
                if (!$row.Owner -or $row.ClosedBy -cnotin $List.Heavy.Id) { "consumers: rewrite has no owner or closing check: $name" }
                if ($row.State -ceq 'pending') { if (!$exists) { "consumers: adapter removed before its rewrite was recorded: $name" } }
                elseif ($row.State -ceq 'done') {
                    if ($exists) { "consumers: old adapter still beside its replacement: $name" }
                    if (!$row.Replacement -or !(Test-Path -LiteralPath "$Root/$($row.Replacement)")) {
                        "consumers: replacement is missing: $name"
                    }
                } else { "consumers: unknown rewrite state: $name" }
            }
            default { "consumers: no decision for $name" }
        }
    }
}

function Test-Exports([string] $Root, [hashtable] $List, [string[]] $Files) {
    $listed = @($List.Names.Exports.Values | ForEach-Object { $_ } | Sort-Object -Unique -CaseSensitive)
    $found = foreach ($file in $Files) {
        if ($file -cmatch '^(markdowns|documents|tools/tests)/|\.md$') { continue }
        foreach ($match in [regex]::Matches([string](Get-Content -LiteralPath "$Root/$file" -Raw), $List.Names.SymbolPattern)) {
            $match.Value
        }
    }
    $found = @($found | Sort-Object -Unique -CaseSensitive)
    foreach ($name in $found) { if ($name -cnotin $listed) { "consumers: unlisted export $name" } }
    foreach ($name in $listed) { if ($name -cnotin $found) { "consumers: listed export not in source: $name" } }
}

# Fixture register: section counts, unique sources, a check link with a real heading and a disposition.
function Test-Register([string] $Root, [hashtable] $List) {
    $folder = "$Root/markdowns/plan/coverage"
    $section = $null
    $count = @{ Scene = 0; Support = 0; Validation = 0 }
    $sources = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $headings = @{}
    foreach ($line in Get-Content -LiteralPath "$folder/fixtures.md") {
        if ($line -cmatch '^## (Scene|Project|Validation)') {
            $section = @{ Scene = 'Scene'; Project = 'Support'; Validation = 'Validation' }[$Matches[1]]
        }
        if ($line -cnotmatch '^\| E\d') { continue }
        $cells = @($line.Split('|') | ForEach-Object Trim)
        $source = $cells[2].Trim([char]'`')
        $count[$section]++
        if ($sources.ContainsKey($source)) { "consumers: register repeats $source" }
        $sources[$source] = $cells[3]
        if ($cells.Count -ne 6 -or !$cells[4]) { "consumers: register has no disposition for $source"; continue }
        $links = [regex]::Matches($cells[3], '\]\(([^)#]+)#([^)]+)\)')
        if (!$links.Count) { "consumers: register has no check for $source" }
        foreach ($link in $links) {
            $target = "$folder/$($link.Groups[1].Value)"
            if (!$headings.ContainsKey($target)) {
                $headings[$target] = @(Get-Content -LiteralPath $target | Where-Object { $_.StartsWith('#') } | ForEach-Object {
                    ($_ -replace '^#+ ', '').ToLowerInvariant() -replace '[^a-z0-9 _-]', '' -replace ' ', '-'
                })
            }
            if ($link.Groups[2].Value -cnotin $headings[$target]) {
                "consumers: register links to a missing heading for $source"
            }
        }
    }
    foreach ($key in 'Scene', 'Support', 'Validation') {
        if ($count[$key] -ne $List.Register[$key]) { "consumers: register $key has $($count[$key]) rows, expected $($List.Register[$key])" }
    }
    foreach ($name in $requiredScenarios) {
        if ($name -cnotin $List.Scenarios.Name) { "consumers: scenario $name is not mapped" }
    }
    foreach ($scenario in $List.Scenarios) {
        if (!$sources.ContainsKey($scenario.Source) -or $sources[$scenario.Source] -cnotmatch "\[$([regex]::Escape($scenario.Check))\]") {
            "consumers: scenario $($scenario.Name) has no register row for $($scenario.Check)"
        }
    }
}

# Every light R0 finding. Passing shows the inventory is complete, not that any consumer works.
function Compare-Consumers([string] $Root, [hashtable] $List, [hashtable] $Inventory) {
    $Root = [IO.Path]::GetFullPath($Root)
    $files = @(Get-CheckoutFiles $Root)
    if (!$files) { return 'consumers: the checkout lists no files' }
    Test-Consumers $Root $List $Inventory $files
    Test-Adapters $Root $List $files
    Test-Exports $Root $List $files
    Test-Register $Root $List
    foreach ($record in $Inventory.Packages | Where-Object State -eq 'current') { Test-Package $Root $record $Inventory }
    foreach ($record in $Inventory.Experiences | Where-Object State -eq 'current') { Test-Experience $Root $record }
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

# The prefixed exports of a built module must be exactly the frozen ones for its profile.
function Compare-BuiltExports([string] $Name, [byte[]] $Bytes, [string] $Profile, [hashtable] $List) {
    $prefix = $List.Names.Exports.direct[0].Split('_')[0] + '_'
    $found = @(Get-WasmExports $Bytes | Where-Object { $_.StartsWith($prefix, [StringComparison]::Ordinal) } | Sort-Object -CaseSensitive)
    $expected = @($List.Names.Exports[$Profile] | Sort-Object -CaseSensitive)
    if (($found -join ',') -cne ($expected -join ',')) { "consumers: $Name exports $($found -join ', ')" }
}

# A rewritten packer must reproduce the old bytes.
function Compare-Artifact([string] $Reference, [string] $Built) {
    foreach ($path in $Reference, $Built) {
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return "consumers: missing artifact $path" }
    }
    if ((Get-FileHash -LiteralPath $Reference).Hash -cne (Get-FileHash -LiteralPath $Built).Hash) {
        "consumers: $([IO.Path]::GetFileName($Built)) differs from its reference"
    }
}
