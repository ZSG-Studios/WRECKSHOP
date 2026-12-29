#Requires -Version 7.2
# Reads what the checkout declares and compares it with tools/tests/expected.psd1.
# Package and experience IDs come from manifests, never from folder names.

# Loaded before workspace.ps1, so it sets the same module folder.
$env:PSModulePath = "$PSHOME/Modules"
# Addon builds hash the engine with the toolchain folders first on Path, so find Git now.
$gitProgram = (Get-Command git -CommandType Application -TotalCount 1 -ErrorAction Ignore).Source

function Get-Inventory([string] $Path = "$PSScriptRoot/tests/expected.psd1") {
    return Import-PowerShellDataFile -LiteralPath $Path
}

# Flat manifests only: comments, `key = "text"` and `key = ["a"]`. Anything else is an error.
function Read-Manifest([string] $Root, [string] $Path) {
    if (!(Test-Path -LiteralPath "$Root/$Path" -PathType Leaf)) { throw "inventory: missing input $Path" }
    $values = @{}
    foreach ($line in Get-Content -LiteralPath "$Root/$Path") {
        if ($line -match '^\s*(#.*)?$') { continue }
        if ($line -cmatch '^([a-z_]+) = "([^"\\]*)"\s*$') {
            $key = $Matches[1]
            $value = $Matches[2]
        } elseif ($line -cmatch '^([a-z_]+) = \[((?:\s*"[^"\\]*"\s*,?)*)\]\s*$') {
            $key = $Matches[1]
            $value = [string[]]@([regex]::Matches($Matches[2], '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
        } else { throw "inventory: unreadable line in ${Path}: $line" }
        if ($values.ContainsKey($key)) { throw "inventory: duplicate key $key in $Path" }
        $values[$key] = $value
    }
    return $values
}

# Exact field set and values. List order matters.
function Compare-Manifest([string] $Root, [string] $Path, [hashtable] $Expected) {
    try { $actual = Read-Manifest $Root $Path } catch { return $_.Exception.Message }
    foreach ($key in (@($actual.Keys) + @($Expected.Keys) | Sort-Object -Unique)) {
        if (!$actual.ContainsKey($key) -or !$Expected.ContainsKey($key) -or
            (@($actual[$key]) -join "`n") -cne (@($Expected[$key]) -join "`n") -or
            @($actual[$key]).Count -ne @($Expected[$key]).Count -or
            ($actual[$key] -is [array]) -ne ($Expected[$key] -is [array])) {
            "inventory: mismatch ${Path}: $key"
        }
    }
}

function Get-FolderFiles([string] $Root, [string] $Path) {
    foreach ($file in Get-ChildItem -LiteralPath "$Root/$Path" -File -Recurse -Force) {
        [IO.Path]::GetRelativePath("$Root/$Path", $file.FullName).Replace('\', '/')
    }
}

function Test-Package([string] $Root, [hashtable] $Record, [hashtable] $Inventory) {
    $path = $Record.Path
    Compare-Manifest $Root "$path/addon.toml" @{
        id = $Record.Id; version = $Record.Version; language = $Record.Language; shared = $Record.Shared
        client = 'client/profile.toml'; server = 'server/profile.toml'
    }
    foreach ($realm in 'client', 'server') {
        $profile = @{ realm = $realm; module = $Record.Shared }
        if ($realm -ceq 'server' -and $Record.ContainsKey('ServerRequests')) {
            $requests = $Record.ServerRequests
            if ($requests -isnot [array] -or @($requests | Where-Object { $_ -isnot [string] }).Count) {
                "inventory: ServerRequests must be a string array for $path"
            } else {
                $profile.requests = $requests
            }
        }
        Compare-Manifest $Root "$path/$realm/profile.toml" $profile
    }
    $suiteFile = "$path/tests/validation.toml"
    try {
        $suite = (Read-Manifest $Root $suiteFile).suite
        if (!($Inventory.Suites | Where-Object { $_.Id -ceq $suite -and $_.State -eq 'current' })) {
            "inventory: unknown suite $suite in $suiteFile"
        } else { Compare-Manifest $Root $suiteFile @{ suite = $Record.Suite } }
    } catch { $_.Exception.Message }
    $declared = @('addon.toml', 'client/profile.toml', 'server/profile.toml', 'tests/validation.toml')
    foreach ($source in $Record.Sources) {
        $file = "$($Record.Shared)/$source"
        $declared += $file
        $item = Get-Item -LiteralPath "$Root/$path/$file" -ErrorAction SilentlyContinue
        if (!$item) { "inventory: missing input $path/$file" }
        elseif (!$item.Length) { "inventory: empty input $path/$file" }
    }
    foreach ($file in Get-FolderFiles $Root $path) {
        if ($file -cnotin $declared) { "inventory: unexpected file $path/$file" }
    }
}

function Test-Experience([string] $Root, [hashtable] $Record) {
    $path = $Record.Path
    Compare-Manifest $Root "$path/experience.toml" @{
        id = $Record.Id; version = $Record.Version; game_mode = $Record.GameMode; addons = [string[]]$Record.Addons
    }
    Compare-Manifest $Root "$path/shared/profile.toml" @{ game_mode = $Record.GameMode }
    Compare-Manifest $Root "$path/client/profile.toml" @{ realm = 'client'; addons = [string[]]$Record.Client }
    Compare-Manifest $Root "$path/server/profile.toml" @{ realm = 'server'; addons = [string[]]$Record.Server }
    $declared = 'experience.toml', 'shared/profile.toml', 'client/profile.toml', 'server/profile.toml'
    if ($Record.Suite) {
        Compare-Manifest $Root "$path/tests/validation.toml" @{ suite = $Record.Suite }
        $declared += 'tests/validation.toml'
    }
    $files = @(Get-FolderFiles $Root $path)
    if ($Record.ContainsKey('Documentation')) {
        if ($Record.Documentation -isnot [string] -or $Record.Documentation -cne 'README.md') {
            "inventory: Documentation must be README.md for $path"
        } else {
            $declared += 'README.md'
            if ('README.md' -cnotin $files) { "inventory: missing input $path/README.md" }
        }
    }
    # Fixtures and expected output live below tests/<folder>/; everything else is declared.
    foreach ($file in $files) {
        if ($file -cnotin $declared -and !($Record.Suite -and $file -cmatch '^tests/[^/]+/')) {
            "inventory: unexpected file $path/$file"
        }
    }
}

# Cargo decides what a member is, including path dependencies it adds by itself.
function Get-CargoMembers([string] $Root) {
    $text = & "$PSScriptRoot/cargo.ps1" metadata --no-deps --offline --format-version 1 --manifest-path "$Root/Cargo.toml" 2>&1
    if ($LASTEXITCODE) { throw "inventory: cargo metadata failed: $($text -join ' ')" }
    $metadata = ($text | Where-Object { "$_".StartsWith('{') }) | ConvertFrom-Json
    foreach ($package in $metadata.packages) {
        [pscustomobject]@{
            Name = $package.name
            Path = [IO.Path]::GetRelativePath($Root, (Split-Path -Parent $package.manifest_path)).Replace('\', '/')
        }
    }
}

# Package folders sit at addons/<language>/<type>, experiences at experiences/<id>.
function Get-PackageFolders([string] $Root, [string] $Top, [int] $Depth, [string] $Manifest) {
    $folders = @(Get-ChildItem -LiteralPath "$Root/$Top" -Directory -ErrorAction SilentlyContinue)
    if ($Depth -eq 2) { $folders = @($folders | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory }) }
    foreach ($folder in $folders | Sort-Object FullName) {
        $path = [IO.Path]::GetRelativePath($Root, $folder.FullName).Replace('\', '/')
        $id = $null
        $errorText = $null
        try { $id = (Read-Manifest $Root "$path/$Manifest").id } catch { $errorText = $_.Exception.Message }
        [pscustomobject]@{ Id = $id; Path = $path; Error = $errorText }
    }
}

function Compare-Set([string] $Kind, [object[]] $Records, [object[]] $Found) {
    $current = @($Records | Where-Object State -eq 'current')
    foreach ($item in $Found) {
        if ($item.Error) { $item.Error; continue }
        if (!($current | Where-Object { $_.Id -ceq $item.Id -and $_.Path -ceq $item.Path })) {
            "inventory: unexpected $Kind $($item.Id) at $($item.Path)"
        }
    }
    foreach ($record in $current) {
        if (!($Found | Where-Object { $_.Id -ceq $record.Id -and $_.Path -ceq $record.Path })) {
            "inventory: missing $Kind $($record.Id) at $($record.Path)"
        }
    }
    foreach ($group in $Found | Where-Object Id | Group-Object Id -CaseSensitive | Where-Object Count -gt 1) {
        "inventory: duplicate $Kind $($group.Name)"
    }
}

# The inventory itself must not name anything twice.
function Test-InventoryRecords([hashtable] $Inventory) {
    $lists = [ordered]@{
        member = @($Inventory.Members.Path); 'package ID' = @($Inventory.Packages.Id)
        'package path' = @($Inventory.Packages.Path); experience = @($Inventory.Experiences.Id)
        subject = @($Inventory.Subjects.Id); suite = @($Inventory.Suites.Id); check = @($Inventory.Checks.Id)
        language = @($Inventory.Languages); file = @($Inventory.Files)
        'xmake command' = @($Inventory.Commands.Xmake); 'launcher command' = @($Inventory.Commands.Launcher)
    }
    foreach ($kind in $lists.Keys) {
        foreach ($group in $lists[$kind] | Group-Object -CaseSensitive | Where-Object Count -gt 1) {
            "inventory: duplicate record $kind $($group.Name)"
        }
    }
    foreach ($package in $Inventory.Packages | Where-Object State -eq 'current') {
        if ($package.Language -cnotin $Inventory.Languages) {
            "inventory: unknown language $($package.Language) for package $($package.Id)"
        }
    }
    foreach ($suite in $Inventory.Suites) {
        $cases = @($suite.Cases) + @($suite.Pass) + @($suite.Refused) + @($suite.Control) | Where-Object { $_ }
        foreach ($group in $cases | Group-Object -CaseSensitive | Where-Object Count -gt 1) {
            "inventory: duplicate case $($suite.Id)/$($group.Name)"
        }
    }
}

# Command lists as xmake and the launcher declare them.
function Test-Commands([string] $Root, [hashtable] $Inventory) {
    $lists = @{
        'xmake.lua' = @('\{nil, "command", "v", "list", "([^"]+)"\}', $Inventory.Commands.Xmake)
        'tools/wreckshop.ps1' = @('\[ValidateSet\(([^)]+)\)\]\s*\[string\] \$Command', $Inventory.Commands.Launcher)
    }
    foreach ($file in $lists.Keys) {
        $match = [regex]::Match((Get-Content -LiteralPath "$Root/$file" -Raw), $lists[$file][0])
        $declared = @($match.Groups[1].Value -split ',' | ForEach-Object { $_.Trim().Trim("'") } | Sort-Object)
        if (($declared -join ',') -cne (($lists[$file][1] | Sort-Object) -join ',')) {
            "inventory: mismatch ${file}: commands"
        }
    }
}

# delivery.md "Qualification order" against the check list: ID, lead and stage.
function Test-Checks([string] $Root, [hashtable] $Inventory) {
    $plan = Get-Content -LiteralPath "$Root/markdowns/plan/delivery.md" -Raw
    $sections = [regex]::Matches($plan, '(?ms)^## Qualification order[ \t]*\r?\n(.*?)(?=^## |\z)')
    if ($sections.Count -ne 1) { return 'inventory: expected one qualification section' }
    $section = $sections[0].Groups[1].Value
    $table = [regex]::Matches($section, '(?m)^\| \[([^\]\r\n]+)\]\([^\r\n)]*\) \|[^|\r\n]*\| ([^|\r\n]+?) \| (\d+) \|')
    if ([regex]::Matches($section, '(?m)^[ \t]*\|[ \t]*\[').Count -ne $table.Count) {
        'inventory: malformed qualification row'
    }
    $rows = foreach ($match in $table) {
        "$($match.Groups[1].Value)|$($match.Groups[2].Value)|$($match.Groups[3].Value)"
    }
    # A repeated row still matches both membership checks below. Check multiplicity by ID.
    $seenChecks = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($row in $rows) {
        $checkId = $row.Split('|')[0]
        if (!$seenChecks.Add($checkId)) { "inventory: duplicate qualification row $checkId" }
    }
    $listed = $Inventory.Checks | ForEach-Object { "$($_.Id)|$($_.Lead)|$($_.Stage)" }
    foreach ($row in $rows) { if ($row -cnotin $listed) { "inventory: missing check $row" } }
    foreach ($row in $listed) { if ($row -cnotin $rows) { "inventory: unexpected check $row" } }
}

# Pin names against the hand-written list, so a pin left in or brought back is named.
function Compare-Pins([string] $Root, [hashtable] $Inventory) {
    $found = @{
        'tools/windows/packages.psd1' = @((Import-PowerShellDataFile -LiteralPath "$Root/tools/windows/packages.psd1").Keys)
        'tools/windows/rust.psd1' = @((Import-PowerShellDataFile -LiteralPath "$Root/tools/windows/rust.psd1").Components.Keys)
    }
    foreach ($file in $found.Keys) {
        $expected = @($Inventory.Pins[$file])
        foreach ($name in $found[$file]) { if ($name -cnotin $expected) { "inventory: unexpected pin $name in $file" } }
        foreach ($name in $expected) { if ($name -cnotin $found[$file]) { "inventory: missing pin $name in $file" } }
    }
}

# Returns every disagreement. An empty result means the checkout matches the inventory.
function Compare-Inventory([string] $Root, [hashtable] $Inventory) {
    $Root = [IO.Path]::GetFullPath($Root)
    Test-InventoryRecords $Inventory
    Test-Commands $Root $Inventory
    Test-Checks $Root $Inventory
    Compare-Pins $Root $Inventory

    $members = @(Get-CargoMembers $Root)
    $expected = @($Inventory.Members | Where-Object State -eq 'current')
    foreach ($member in $members) {
        if ($member.Path -cnotin $expected.Path) { "inventory: unexpected member $($member.Path)" }
    }
    foreach ($record in $expected) {
        $member = $members | Where-Object Path -ceq $record.Path
        if (!$member) { "inventory: missing member $($record.Path)" }
        elseif ($member.Name -cne $record.Name) { "inventory: mismatch $($record.Path)/Cargo.toml: name" }
    }
    $manifest = Get-Content -LiteralPath "$Root/Cargo.toml" -Raw
    $match = [regex]::Match($manifest, '(?ms)^\[workspace\]\s*$.*?^exclude\s*=\s*\[(.*?)\]')
    $excluded = @([regex]::Matches($match.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    if ((($excluded | Sort-Object) -join "`n") -cne (($Inventory.Excluded | Sort-Object) -join "`n")) {
        'inventory: mismatch Cargo.toml: exclude'
    }

    $packageFolders = @(Get-PackageFolders $Root 'addons' 2 'addon.toml')
    Compare-Set 'package' $Inventory.Packages $packageFolders
    foreach ($record in $Inventory.Packages | Where-Object State -eq 'current') {
        if ($packageFolders.Path -ccontains $record.Path) { Test-Package $Root $record $Inventory }
    }

    $experienceFolders = @(Get-PackageFolders $Root 'experiences' 1 'experience.toml')
    Compare-Set 'experience' $Inventory.Experiences $experienceFolders
    foreach ($record in $Inventory.Experiences | Where-Object State -eq 'current') {
        if ([bool]$record.Suite -eq [bool]$record.SuitePending) {
            "inventory: experience $($record.Id) needs exactly one of Suite or SuitePending"
        }
        if ($experienceFolders.Path -ccontains $record.Path) { Test-Experience $Root $record }
    }
}

# Freeze the supported movement packages independently of the selected children.
function Compare-MovementSelection([object[]] $Packages, [string[]] $Languages) {
    $supported = 'rust', 'c', 'cpp', 'zig', 'odin', 'c3', 'assemblyscript', 'csharp', 'luau'
    $selected = if ($Languages) { $Languages } else { $supported }
    foreach ($language in $selected) {
        if ($language -cnotin $supported) { "inventory: unsupported movement language $language"; continue }
        $matchesForLanguage = @($Packages | Where-Object {
            $_.Id -ceq "movement-$language" -and $_.Language -ceq $language -and
            $_.Suite -ceq 'movement-abi-v2' -and $_.State -ceq 'current'
        })
        if ($matchesForLanguage.Count -ne 1) {
            "inventory: expected one current movement package for $language"
        }
    }
}

# Every expected key exactly as often as it is listed. Used for matrix children,
# script cases and Cargo test names.
function Compare-Cases([string[]] $Expected, [string[]] $Executed) {
    if (!$Executed.Count) { return 'results: no cases executed' }
    $want = [Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
    $got = [Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
    foreach ($case in $Expected) { $want[$case] = 1 + ($want.ContainsKey($case) ? $want[$case] : 0) }
    foreach ($case in $Executed) { $got[$case] = 1 + ($got.ContainsKey($case) ? $got[$case] : 0) }
    foreach ($case in $got.Keys) {
        if (!$want.ContainsKey($case)) { "results: unexpected case $case" }
        elseif ($got[$case] -gt $want[$case]) { "results: duplicate case $case" }
    }
    foreach ($case in $want.Keys) {
        if (!$got.ContainsKey($case) -or $got[$case] -lt $want[$case]) { "results: missing case $case" }
    }
}

# Reads `cargo test` output. Cargo prints binary headers on stderr and results on stdout,
# so each stream is read in its own order and the two are paired by position.
function Read-CargoTests([string[]] $Lines) {
    $binaries = @()
    $blocks = @()
    $block = $null
    foreach ($line in $Lines) {
        if ($line -cmatch '^\s*Running .*\((?:.*[\\/])?([^\\/()]+?)-[0-9a-f]{16}(?:\.exe)?\)\s*$') {
            $binaries += $Matches[1]
        } elseif ($line -cmatch '^\s*Doc-tests (\S+)\s*$') {
            $binaries += "doc:$($Matches[1])"
        } elseif ($line -cmatch '^running (\d+) tests?$') {
            $block = [pscustomobject]@{ Announced = [int]$Matches[1]; Tests = [Collections.Generic.List[object]]::new(); Total = $null; Filtered = 0 }
            $blocks += $block
        } elseif ($block -and $line -cmatch '^test (.+?) \.\.\. (ok|FAILED|ignored)(?:(?<=ignored), (.+))?$') {
            $block.Tests.Add([pscustomobject]@{
                Name = ($Matches[1] -creplace ' - should panic$', ''); Status = $Matches[2]; Reason = $Matches[3] })
        } elseif ($block -and $line -cmatch '^test result: (ok|FAILED)\. (\d+) passed; (\d+) failed; (\d+) ignored; (?:(\d+) measured; )?(\d+) filtered out(?:; finished in \d+(?:\.\d+)?s)?$') {
            $block.Total = [int]$Matches[2] + [int]$Matches[3] + [int]$Matches[4]
            $block.Filtered = [int]$Matches[6]
            $block | Add-Member -NotePropertyName Summary -NotePropertyValue @{
                Verdict = $Matches[1]; Passed = [int]$Matches[2]; Failed = [int]$Matches[3]
                Ignored = [int]$Matches[4]; Measured = [int]$Matches[5]
            }
            $block = $null
        }
    }
    return [pscustomobject]@{ Binaries = $binaries; Blocks = $blocks }
}

# Returns findings, counts and skip reasons for one `cargo test` log.
function Compare-CargoTests([string[]] $Lines, [hashtable] $Inventory, [switch] $Selected) {
    $problems = @()
    if ($Selected) {
        # Selected runs keep libtest's default output capture. A report is
        # incompatible with a passing selected log. Keep it in the raw log
        # but never take artifact or status evidence from its payload.
        for ($index = 0; $index -lt $Lines.Count; $index++) {
            if ($Lines[$index] -cmatch '^(?:successes|failures):$') {
                $problems += 'results: selected server tests emitted a captured output report'
                $Lines = @($Lines | Select-Object -First $index)
                break
            }
        }
        $summaries = @($Lines -cmatch '^test result:')
        $lastLine = $Lines | Where-Object { $_ -match '\S' } | Select-Object -Last 1
        $requiredPasses = @($Inventory.UnitTests.wreckshop).Count
        if ($requiredPasses -eq 0 -or $summaries.Count -ne 1 -or $lastLine -cne $summaries[0] -or
            $summaries[0] -cnotmatch ('^test result: ok\. ' + $requiredPasses +
                ' passed; 0 failed; 0 ignored; 0 measured; \d+ filtered out; finished in \d+(?:\.\d+)?s$')) {
            $problems += 'results: selected server tests require one terminal successful summary with the exact pass count and zero failures, ignored or measured tests'
        }
    }
    $read = Read-CargoTests $Lines
    if ($Selected -and ($read.Binaries.Count -ne 1 -or $read.Binaries[0] -cne 'wreckshop' -or $read.Blocks.Count -ne 1)) {
        $problems += 'results: selected server tests require one wreckshop binary and one result block'
    }
    $executed = @()
    $skipped = @()
    $counts = @{ passed = 0; failed = 0; ignored = 0; filtered = 0 }
    if (@($Lines -cmatch '^test result:').Count -ne $read.Blocks.Count) {
        $problems += 'results: expected one Cargo summary per test block'
    }
    if (@($Lines -cmatch '^test .+? \.\.\. ').Count -ne @($read.Blocks | ForEach-Object { $_.Tests }).Count) {
        $problems += 'results: unrecognized or misplaced Cargo test row'
    }
    if ($read.Binaries.Count -ne $read.Blocks.Count) {
        $problems += "results: $($read.Binaries.Count) test binaries but $($read.Blocks.Count) result blocks"
    }
    for ($index = 0; $index -lt $read.Blocks.Count; $index++) {
        $block = $read.Blocks[$index]
        $binary = if ($index -lt $read.Binaries.Count) { $read.Binaries[$index] } else { 'unknown' }
        if ($null -eq $block.Total -or $block.Total -ne $block.Tests.Count -or $block.Announced -ne $block.Tests.Count) {
            $problems += "results: ${binary} lists $($block.Tests.Count) tests, Cargo announced $($block.Announced) and totalled $($block.Total)"
        } elseif ($block.Summary.Verdict -cne 'ok' -or $block.Summary.Measured -ne 0 -or
            $block.Summary.Passed -ne @($block.Tests | Where-Object Status -ceq 'ok').Count -or
            $block.Summary.Failed -ne @($block.Tests | Where-Object Status -ceq 'FAILED').Count -or
            $block.Summary.Ignored -ne @($block.Tests | Where-Object Status -ceq 'ignored').Count) {
            $problems += "results: ${binary} Cargo verdict or status counts disagree with the test rows"
        }
        $counts.filtered += $block.Filtered
        foreach ($test in $block.Tests) {
            $key = "${binary}: $($test.Name)"
            $executed += $key
            switch ($test.Status) {
                'ok' { $counts.passed++ }
                'FAILED' { $counts.failed++; $problems += "results: failed case $key" }
                'ignored' {
                    $counts.ignored++
                    $reason = if ($test.Reason) { $test.Reason } else { 'missing: Cargo printed no reason' }
                    $skipped += @{ what = $key; reason = $reason }
                    if ($key -cnotin $Inventory.IgnoredTests) { $problems += "results: ignored case $key" }
                }
            }
        }
    }
    if ($counts.filtered -and !$Selected) { $problems += "results: $($counts.filtered) cases filtered out" }
    $expected = foreach ($binary in $Inventory.UnitTests.Keys) {
        foreach ($name in $Inventory.UnitTests[$binary]) { "${binary}: $name" }
    }
    $problems += @(Compare-Cases $expected $executed)
    $counts.expected = @($expected).Count
    $counts.executed = $executed.Count
    $result = [pscustomobject]@{ Problems = @($problems | Where-Object { $_ }); Counts = $counts; Skipped = $skipped }
    if ($Selected) { $result | Add-Member -NotePropertyName ArtifactLines -NotePropertyValue $Lines }
    return $result
}

# Vendored engines are large, so Git's object IDs plus the local changes stand for them.
function Get-TreeIdentity([string] $Root, [string] $Path) {
    $text = @()
    foreach ($arguments in @('ls-files', '-s'), @('diff', '--binary', '--no-ext-diff')) {
        $text += & $gitProgram -C $Root --no-optional-locks @arguments -- $Path
        if ($LASTEXITCODE) { throw "git $($arguments[0]) failed for $Path" }
    }
    $others = & $gitProgram -C $Root -c core.quotepath=off ls-files --others --exclude-standard -- $Path
    if ($LASTEXITCODE) { throw "git ls-files failed for $Path" }
    foreach ($file in $others) { $text += "$file $((Get-FileHash -LiteralPath "$Root/$file").Hash)" }
    return Get-TextHash ($text -join "`n")
}

function Get-TextHash([string] $Text) {
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}

# Path-to-hash map of the files and folders a result depends on.
function Get-InputHashes([string] $Root, [string[]] $Paths) {
    $Root = [IO.Path]::GetFullPath($Root)
    $hashes = [ordered]@{}
    foreach ($path in $Paths | Sort-Object -Unique) {
        if (!(Test-Path -LiteralPath "$Root/$path")) { throw "inventory: missing input $path" }
        if ($path -cmatch '^engine(/|$)') { $hashes[$path] = Get-TreeIdentity $Root $path; continue }
        foreach ($file in Get-ChildItem -LiteralPath "$Root/$path" -File -Recurse -Force | Sort-Object FullName) {
            $name = [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
            $hashes[$name] = (Get-FileHash -LiteralPath $file.FullName).Hash
        }
    }
    return $hashes
}

# 'current', or 'stale: <path>' for the first changed, removed or added input. Never edits a receipt.
function Get-ResultState([string] $Root, [Collections.IDictionary] $Inputs, [string[]] $Paths) {
    if (!$Paths -or !$Inputs.Count) { return 'stale: the receipt lists no inputs' }
    try { $now = Get-InputHashes $Root $Paths } catch { return "stale: $($_.Exception.Message)" }
    foreach ($name in @($Inputs.Keys) + @($now.Keys) | Sort-Object -Unique) {
        if ($Inputs[$name] -cne $now[$name]) { return "stale: $name" }
    }
    return 'current'
}

# Only this package's inventory rows, so an unrelated row keeps its result current.
function Get-RecordHash([hashtable] $Inventory, [string] $AddonId) {
    $record = $Inventory.Packages | Where-Object Id -ceq $AddonId
    if (!$record) { return 'missing' }
    $suite = $Inventory.Suites | Where-Object Id -ceq $record.Suite
    $text = foreach ($table in $record, $suite) {
        foreach ($key in $table.Keys | Sort-Object) { "$key=$(@($table[$key]) -join ',')" }
    }
    # A change to the common wire cases changes the meaning of a guest pass.
    $wire = ($Inventory.Suites | Where-Object Id -ceq 'worker-abi').Cases -cmatch '^[VR]\d+$'
    $text += "wire=$($wire -join ',')"
    return Get-TextHash ($text -join "`n")
}

# Inputs every Cargo build in this checkout shares.
function Get-BuildInputs {
    'Cargo.toml', 'Cargo.lock', '.cargo', 'tools/cargo.ps1', 'tools/workspace.ps1', 'tools/wreckshop.ps1',
    'tools/runs.ps1', 'tools/discovery.ps1', 'tools/windows'
}

# A guest result: its package, the SDK parts its language uses, its builder and the worker.
function Get-AddonInputs([hashtable] $Record, [string] $Profile) {
    Get-BuildInputs
    $Record.Path
    'game/runtime/addon-worker', 'game/runtime/bindings', 'engine/wasmtime'
    'tools/addons/build.ps1', 'tools/addons/catalog.psd1', 'tools/tests/abi.ps1'
    'tools/tests/suites/native-abi/checks.ps1', 'tools/tests/suites/native-abi/evidence.ps1'
    foreach ($case in 'guest-wire-order', 'guest-recovery-totals', 'guest-terminal') {
        "tools/tests/suites/native-abi/cases/$case.ps1"
    }
    switch ($Profile) {
        'direct' {
            'tools/addons/direct.ps1'
            if ($Record.Language -in 'c', 'cpp') { 'sdk/abi' }
        }
        'luau' { 'tools/addons/scripts.ps1', 'sdk/abi', 'sdk/runtimes/luau' }
        'dotnet' { 'tools/addons/dotnet', 'sdk/abi', 'sdk/languages/csharp', 'sdk/runtimes/dotnet' }
    }
}

# A host result from `build` or `test`.
function Get-WorkspaceInputs {
    Get-BuildInputs
    'game', 'engine', 'addons', 'experiences', 'tools/tests/expected.psd1'
    'tools/addons/dotnet/pack' # a workspace member whose tests `test` runs
}

function Get-LayoutInputs([hashtable] $Inventory) {
    $Inventory.Files
    'Cargo.toml', 'Cargo.lock', '.cargo', 'engine', 'tools', 'game', 'addons', 'experiences', 'sdk', 'markdowns/plan/delivery.md'
}

function Get-CheckoutFiles([string] $Root) {
    $encoding = [Console]::OutputEncoding
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    try {
        $text = @(git -C $Root ls-files -z --cached --others --exclude-standard -- . ':!engine' ':!LICENSES') -join "`n"
        if ($LASTEXITCODE) { throw "consumers: git ls-files failed in $Root" }
    } finally { [Console]::OutputEncoding = $encoding }
    $text.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries) |
        Where-Object { Test-Path -LiteralPath "$Root/$_" -PathType Leaf } |
        Sort-Object -Unique -CaseSensitive
}

# Target and R0 read checkout-wide sources. Keep directory hashing for their
# fixed inputs and include other tracked and new files without scanning ignored
# dependency caches such as website/node_modules.
function Get-CheckoutInputs([string] $Root, [string[]] $Known) {
    $covered = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($path in $Known) {
        if ($covered.Add($path)) { $path }
    }
    foreach ($file in Get-CheckoutFiles $Root) {
        if (!$covered.Contains($file) -and !$covered.Contains($file.Split('/')[0])) { $file }
    }
}

function Get-TargetInputs([string] $Root) {
    $known = @(Get-WorkspaceInputs) + @('documents', 'editor', 'markdowns', 'sdk', 'tools', 'xmake.lua')
    Get-CheckoutInputs $Root $known
}

# Compares one stored receipt with the checkout.
function Get-ReceiptState([string] $Root, [hashtable] $Inventory, $Receipt) {
    $inputs = @{}
    if ($Receipt.inputs) { foreach ($entry in $Receipt.inputs.PSObject.Properties) { $inputs[$entry.Name] = $entry.Value } }
    $paths = @($Receipt.inputPaths)
    if ($Receipt.subject -cin 'workspace/target','workspace/consumers' -and $paths.Count) {
        try { $paths = @(Get-CheckoutInputs $Root $paths) }
        catch { return "stale: $($_.Exception.Message)" }
    }
    $state = Get-ResultState $Root $inputs $paths
    if ($state -eq 'current' -and $Receipt.addon -and
        (Get-RecordHash $Inventory $Receipt.addon) -cne $Receipt.recordSha256) {
        return 'stale: tools/tests/expected.psd1 record'
    }
    return $state
}
