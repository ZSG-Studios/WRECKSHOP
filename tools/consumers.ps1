#Requires -Version 7.2
# R0: compares the checkout with the frozen list in tools/tests/consumers.psd1.
. "$PSScriptRoot/discovery.ps1"
. "$PSScriptRoot/consumers-artifacts.ps1"

# Rows the plan and Server's review require. The check holds them, so editing the list alone fails.
$requiredConsumers = @(1..16 | ForEach-Object { 'C{0:D2}' -f $_ }) + @(1..337 | ForEach-Object { 'D{0:D2}' -f $_ })
$requiredScenarios = 'identity', 'impairment', 'rejoin'
$requiredCases = @(1..5 | ForEach-Object { "R4-IDENTITY-0$_" }) + @(1..6 | ForEach-Object { "R4-IMPAIRMENT-0$_" }) +
    @(1..7 | ForEach-Object { "R4-REJOIN-0$_" })
$caseFields = 'Setup', 'Action', 'Expect', 'MustFail', 'Owner'
# Decision, then owner, closing check, replacement and state of a rewrite.
$rewriteByTooling = 'rewrite|Tooling & Builds|{0}|tools/addons/dotnet/pack|done'
$frozenAdapters = @{
    'sdk/runtimes/luau/adapter.cpp' = 'shim'
    'sdk/runtimes/dotnet/reactor.c' = 'shim'
    'sdk/runtimes/dotnet/defer.h' = 'shim'
    'sdk/runtimes/dotnet/framework.s' = 'shim'
    'sdk/runtimes/dotnet/network-deny.c' = 'shim'
    'sdk/runtimes/dotnet/noncrypto.h' = 'shim'
    'tools/addons/dotnet/pack.mjs' = $rewriteByTooling -f 'adapter-bytes'
    'tools/addons/dotnet/validate.mjs' = $rewriteByTooling -f 'validator-refuses'
    'tools/addons/dotnet/build.ps1 Build-ManagedPayload' = $rewriteByTooling -f 'adapter-bytes'
    'tools/addons/dotnet/bindings.ps1' = 'keep'
    'tools/addons/dotnet/bindings.proj' = 'keep'
}
# The word each damaged module's refusal must hold. An empty one would accept any refusal.
$frozenBadModules = [ordered]@{
    'wrong-magic' = 'not a core Wasm module'
    'truncated' = 'invalid module'
    'framework-byte' = 'framework segment'
    'export-renamed' = '{Symbol}_managed_tocks'
    'memory-renamed' = 'memorz'
    'import-renamed' = 'proc_exix'
    'import-module' = 'wasi_snapshot_preview9'
}
# SHA-256 over what the search covers: its terms, exclusions, adapter folders and folder rows.
$scopeHash = '97B79C6DAD1B512DA05A976442FAABB53356939AC96145B5829F5A4A8048F04E'
$requiredChecks = 'artifacts-current', 'exports-built', 'no-build-paths', 'startup-catalog', 'startup-worker', 'adapter-bytes', 'validator-refuses'
# SHA-256 over the link numbers and every scenario case. Changing one changes it here too.
$scenarioHash = 'CCF1FCA67B308649EE84C4821F9786C6B6A381C61B5BC2CAE74D7FB610B0E829'
# SHA-256 over every anchor's What, File and Text. Changing an anchor changes it here too.
$anchorHash = '68CD8FE215C6AE869815D61AEC5E26681ADB083D4CDE534DCAEB284AADD2CF75'
# D-22 retired the JavaScript and TypeScript fixtures and the QuickJS runtime. They stay gone:
# no file in their folders, and no source names them outside the loader's refusal cases.
$retiredFolders = 'addons/javascript/', 'addons/typescript/', 'sdk/runtimes/quickjs/'
# rquickjs and libquickjs-sys are the Rust bindings of the runtime.
$retiredNames = '(?i)\b(movement-(java|type)script|(lib|r)?quickjs)\b'
# Retired as languages too, so no package can bring one back under another name.
$retiredTargets = 'javascript', 'typescript'
$retiredNamedIn = 'game/runtime/addon-host/tests.rs', 'tools/consumers.ps1'
# A named result stays current only if its receipt hashed at least these.
$resultInputs = 'Cargo.lock', 'addons', 'game', 'sdk', 'tools'
# Recording a result edits these two, so a result holds their expected values as one hash instead.
$recordFiles = 'tools/consumers.ps1', 'tools/tests/consumers.psd1'
$registerRows = @{ Scene = 48; Support = 35; Validation = 45 }

function Get-ConsumerList([string] $Path = "$PSScriptRoot/tests/consumers.psd1") {
    return Import-PowerShellDataFile -LiteralPath $Path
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
        elseif ($row.Holds -and (Get-Code "$Root/$($row.Path)") -cnotmatch [regex]::Escape($row.Holds)) {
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

function Get-LatestConsumerRun([string] $Root, [string] $Subject, [string] $Label) {
    # Look for starts, not just completed receipts. New-RunId adds the numeric
    # collision suffix before the optional label. Retain the earlier UTC format.
    $attempts = foreach ($tree in 'logs', 'testing', 'validation') {
        $folder = "$Root/.data/$tree/$subject"
        if (!(Test-Path -LiteralPath $folder)) { continue }
        Get-ChildItem -LiteralPath $folder -Directory -Force -ErrorAction Stop | ForEach-Object Name
    }
    $runs = foreach ($name in @($attempts | Sort-Object -Unique -CaseSensitive)) {
        $format = 'yyyy-MM-dd_HH-mm-ss'
        $sequence = 1
        if ($name -cmatch '^(\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d)(?:_(\d{2,}))?(?:-(?=[a-z0-9-]{1,40}$)(?<RunLabel>[a-z0-9]+(?:-[a-z0-9]+)*))?$') {
            $stamp = $Matches[1]
            if ($Matches[2]) { $sequence = [long]$Matches[2] }
        } elseif ($name -cmatch '^(\d{4}-\d\d-\d\dT\d\d-\d\d-\d\d\.\d{3}Z)-[0-9a-f]{8}(?:-(?=[a-z0-9-]{1,40}$)(?<RunLabel>[a-z0-9]+(?:-[a-z0-9]+)*))?$') {
            $format = 'yyyy-MM-ddTHH-mm-ss.fffZ'
            $stamp = $Matches[1]
        } else { throw "consumers: unrecognized $Label run directory" }
        $start = [datetime]::ParseExact($stamp, $format, [cultureinfo]::InvariantCulture, 'AssumeUniversal, AdjustToUniversal')
        [pscustomobject]@{ Name = $name; RunLabel = [string]$Matches.RunLabel; Start = $start; Sequence = $sequence; Format = $format; Stamp = $stamp }
    }
    $latest = @($runs | Sort-Object Start, Sequence -Descending | Select-Object -First 2)
    if (!$latest.Count) { throw "consumers: run $Label first" }
    $run = $latest[0]
    # Collision suffixes increase only for the same label. Inspect all starts at the latest stamp.
    if (($latest.Count -gt 1 -and $run.Start -eq $latest[1].Start -and $run.Sequence -eq $latest[1].Sequence) -or
        @($runs | Where-Object { $_.Start -eq $run.Start -and $_.RunLabel -cne $run.RunLabel }).Count) {
        throw "consumers: ambiguous newest $Label attempt"
    }
    return $run
}

# Check the original JSON timestamps before ConvertFrom-Json can infer the local offset.
function Read-ConsumerRun([string] $Root, [string] $Subject, [string] $Label) {
    $run = Get-LatestConsumerRun $Root $Subject $Label
    $path = ".data/validation/$Subject/$($run.Name)/result.json"
    try {
        $bytes = [IO.File]::ReadAllBytes("$Root/$path")
        $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes)
        $json = [Text.Json.JsonDocument]::Parse($text, [Text.Json.JsonDocumentOptions]::new())
        try {
            if ($json.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Expected one receipt object' }
            $times = foreach ($field in 'startedAt', 'finishedAt') {
                $value = $json.RootElement.GetProperty($field)
                if ($value.GetString() -cnotmatch '(?:Z|[+-]\d{2}:\d{2})\z') { throw 'Missing UTC offset' }
                $value.GetDateTimeOffset()
            }
        } finally { $json.Dispose() }
        $receipt = $text | ConvertFrom-Json -NoEnumerate -ErrorAction Stop
    } catch { throw "consumers: newest $Label receipt missing or unreadable" }
    if ($receipt.run -isnot [string] -or $receipt.subject -isnot [string] -or
        $receipt.run -cne $run.Name -or $receipt.subject -cne $Subject -or
        $receipt.command -isnot [array] -or $receipt.command.Count -lt 2 -or
        $receipt.command.Where({ $_ -isnot [string] }).Count -or $receipt.command[0] -cne 'tools/wreckshop.ps1' -or
        $times[0].UtcDateTime.ToString($run.Format, [cultureinfo]::InvariantCulture) -cne $run.Stamp -or
        $times[1] -lt $times[0] -or $times[1] -gt [datetimeoffset]::UtcNow) {
        throw "consumers: mismatched $Label run, source or target"
    }
    [pscustomobject]@{
        Receipt = $receipt; Path = $path; Run = $run
        Sha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    }
}

# Match the launcher command before trusting a guest receipt. The launcher records the
# original selector names (including aliases and comma-separated language lists).
function Test-GuestSelection([string] $Root, [string[]] $Command, [string] $Language) {
    $action = $Command[1]
    if ($action -notin 'addons', 'check', 'check-addon', 'abi') { return $false }
    $index = 2
    if ($action -eq 'check-addon') {
        if ($Command[$index] -cne "movement-$Language") { return $false }
        $index++
    }
    if ($Command[$index] -ceq '-Language') {
        if ($action -notin 'addons','check') { return $false }
        $catalog = Import-PowerShellDataFile -LiteralPath "$Root/tools/addons/catalog.psd1"
        $target = @($catalog.Targets | Where-Object Id -ceq $Language)
        if ($target.Count -ne 1) { return $false }
        $index++
        $selected = $false
        while ($index -lt $Command.Count -and !$Command[$index].StartsWith('-')) {
            foreach ($value in $Command[$index].Split(',')) {
                if ($value.Trim() -in $target[0].Id, $target[0].Name, $target[0].Alias) { $selected = $true }
            }
            $index++
        }
        if (!$selected) { return $false }
    }
    foreach ($flag in '-Offline', '-Rebuild', '-KeepRuns', '-RunLabel') {
        if ($index -ge $Command.Count -or $Command[$index] -cne $flag) { continue }
        $index++
        if ($flag -cin '-KeepRuns', '-RunLabel') {
            if ($index -ge $Command.Count -or !$Command[$index] -or $Command[$index].StartsWith('-')) { return $false }
            $index++
        }
    }
    return $index -eq $Command.Count
}

# Each product can come from its own build. Reconstruct the required inputs from its package.
function Get-ConsumerGuestReceipt([string] $Root, [hashtable] $Inventory, $Product) {
    $language = $Product.Language
    $id = "movement-$language"
    $subject = "addons/$language/movement"
    $packages = @($Inventory.Packages | Where-Object {
        $_.State -ceq 'current' -and $_.Id -ceq $id -and $_.Path -ceq $subject -and $_.Language -ceq $language
    })
    if ($packages.Count -ne 1) { throw "consumers: expected one current $id package" }
    $attempt = Read-ConsumerRun $Root $subject $id
    $built = $attempt.Receipt
    if ($built.result -isnot [string] -or $built.result -cne 'pass' -or
        ($built.exitCode -isnot [int] -and $built.exitCode -isnot [long]) -or $built.exitCode -ne 0) {
        throw "consumers: the latest $id build did not pass"
    }
    $required = @(Get-AddonInputs $packages[0] $Product.Profile)
    if (!(Test-GuestSelection $Root $built.command $language) -or
        $built.addon -isnot [string] -or $built.addon -cne $id -or
        $built.profile -isnot [string] -or $built.profile -cne $Product.Profile -or
        $built.language -isnot [string] -or $built.language -cne $language -or
        $built.inputPaths -isnot [array] -or $built.inputPaths.Where({ $_ -isnot [string] }).Count -or
        (Compare-Cases $required $built.inputPaths)) {
        throw "consumers: $id receipt identity or input coverage differs"
    }
    $digests = @($built.recordSha256, $built.artifactSha256, $built.moduleSha256)
    if ($built.inputs -isnot [pscustomobject] -or $built.recordSha256 -isnot [string] -or
        $built.artifactSha256 -isnot [string] -or $built.moduleSha256 -isnot [string] -or
        @($built.inputs.PSObject.Properties | Where-Object {
            $_.Value -isnot [string] -or $_.Value -cnotmatch '\A[0-9A-Fa-f]{64}\z'
        }).Count -or $digests.Where({ $_ -isnot [string] -or $_ -cnotmatch '\A[0-9A-Fa-f]{64}\z' }).Count) {
        throw "consumers: $id receipt has invalid digests"
    }
    $state = Get-ReceiptState $Root $Inventory $built
    if ($state -cne 'current') { throw "consumers: $id receipt is $state" }
    if ((Get-FileHash -LiteralPath "$Root/$($attempt.Path)").Hash -cne $attempt.Sha) {
        throw "consumers: $id receipt changed during validation"
    }
    return $built
}

# Only the live consumers entry calls this. Keep the recorded selector in Git
# and resolve it once in a private list before the ordinary per-row checks.
function Resolve-ConsumerResult([string] $Root, [hashtable] $List, [hashtable] $Inventory) {
    if (Get-OpenWork $List) { return }
    $subject = 'workspace/consumers-built'
    $rewrites = @($List.Adapters | Where-Object Decision -ceq 'rewrite')
    $rows = @($List.Heavy) + $rewrites
    $frozen = @($Inventory.Suites | Where-Object Id -ceq 'consumers-built' | ForEach-Object Cases)
    if ($rewrites.Count -ne 3 -or (Compare-Cases $requiredChecks $List.Heavy.Id) -or
        (Compare-Cases $requiredChecks $frozen) -or
        @($rows | Where-Object { $_.Result -isnot [string] -or $_.Result -cne $subject }).Count) {
        throw 'consumers: all seven checks and three rewrites must name workspace/consumers-built'
    }

    $attempt = Read-ConsumerRun $Root $subject 'consumers-built'
    $receipt = $attempt.Receipt
    $run = $attempt.Run
    $path = $attempt.Path
    $sha = $attempt.Sha
    $target = (Import-PowerShellDataFile -LiteralPath "$Root/tools/windows/rust.psd1").Target
    if ($receipt.source.commit -isnot [string] -or
        $receipt.source.target -isnot [string] -or $receipt.build.target -isnot [string] -or
        $receipt.source.commit -cnotmatch '^[0-9a-f]{40}$' -or !$target -or
        $receipt.source.target -cne $target -or $receipt.build.target -cne $target -or
        $receipt.command[0] -cne 'tools/wreckshop.ps1' -or $receipt.command[1] -cne 'consumers-built') {
        throw 'consumers: mismatched consumers-built run, source or target'
    }
    $count = $requiredChecks.Count
    $numbers = @($receipt.exitCode, $receipt.counts.expected, $receipt.counts.executed,
        $receipt.counts.passed, $receipt.counts.failed, $receipt.counts.skipped)
    if ($numbers.Where({ $_ -isnot [long] -and $_ -isnot [int] }).Count -or
        $receipt.result -isnot [string] -or $receipt.checks -isnot [array] -or
        $receipt.checks.Where({ $_ -isnot [string] }).Count -or
        $receipt.result -cne 'pass' -or $receipt.exitCode -ne 0 -or
        $receipt.counts.expected -ne $count -or $receipt.counts.executed -ne $count -or
        $receipt.counts.passed -ne $count -or $receipt.counts.failed -ne 0 -or
        $receipt.counts.skipped -ne 0 -or @($receipt.skipped).Count -or
        (Compare-Cases $requiredChecks $receipt.checks)) {
        throw 'consumers: newest consumers-built run did not pass all seven checks'
    }
    if ($receipt.inputPaths -isnot [array] -or $receipt.expected -isnot [string] -or
        $receipt.inputPaths.Where({ $_ -isnot [string] }).Count -or
        (Compare-Cases @(Get-LayoutInputs $Inventory) $receipt.inputPaths)) {
        throw 'consumers: consumers-built input coverage differs from the launcher'
    }
    # Get-InputHashes emits a JSON object of scalar SHA-256 strings, including engine identity.
    $inputEntries = @($receipt.inputs.PSObject.Properties)
    if ($receipt.inputs -isnot [pscustomobject] -or !$inputEntries.Count -or
        @($inputEntries | Where-Object {
            $_.Value -isnot [string] -or $_.Value -cnotmatch '\A[0-9A-Fa-f]{64}\z'
        }).Count) {
        throw 'consumers: consumers-built input digests must be a nonempty object of scalar SHA-256 strings'
    }
    # Both recording files are hashed by the launcher even though their bytes may change at closure.
    if ($recordFiles.Where({ $_ -cnotin $inputEntries.Name }).Count) {
        throw 'consumers: consumers-built receipt omits required recording-file hashes'
    }
    # Reuse the expected-value and checkout comparisons before binding any row.
    $problem = Test-Result $Root $List $requiredChecks[0] $path $subject
    if ($problem) { throw $problem }
    if ((Get-FileHash -LiteralPath "$Root/$path").Hash -cne $sha) {
        throw 'consumers: consumers-built receipt changed during validation'
    }
    foreach ($row in $rows) { $row.Result = $path }
    Write-Host "consumers: $subject run $($run.Name) commit $($receipt.source.commit) target $target SHA256 $sha"
}

# A result is a launcher receipt that passed this check on inputs that still match.
function Test-Result([string] $Root, [hashtable] $List, [string] $Check, [string] $Path, [string] $Name) {
    if (!$Path) { return "consumers: $Name names no result" }
    if ((Split-Path -Leaf $Path) -cne 'result.json') { return "consumers: $Name names no result.json: $Path" }
    if (!(Test-Path -LiteralPath "$Root/$Path" -PathType Leaf)) { return "consumers: $Name names a missing result: $Path" }
    try { $receipt = Get-Content -LiteralPath "$Root/$Path" -Raw | ConvertFrom-Json -ErrorAction Stop }
    catch { return "consumers: $Name names an unreadable result: $Path" }
    if ($receipt.result -cne 'pass') { return "consumers: $Name names a result that did not pass: $Path" }
    if ($receipt.subject -cne 'workspace/consumers-built' -or $Check -cnotin @($receipt.checks)) {
        return "consumers: $Name names a result that did not pass $Check"
    }
    if ($resultInputs.Where({ $_ -cnotin @($receipt.inputPaths) })) { return "consumers: $Name names a result that hashed too little" }
    if ($receipt.expected -cne (Get-ExpectedHash $List)) { return "consumers: $Name names a result for other expected values" }
    $now = Get-InputHashes $Root @($receipt.inputPaths)
    $then = @{}
    foreach ($entry in $receipt.inputs.PSObject.Properties) { $then[$entry.Name] = $entry.Value }
    foreach ($file in @($then.Keys) + @($now.Keys) | Sort-Object -Unique) {
        if ($file -cnotin $recordFiles -and $then[$file] -cne $now[$file]) {
            return "consumers: $Name names a result that is stale: $file"
        }
    }
}

# The expected values a built result was checked against.
function Get-ExpectedHash([hashtable] $List) {
    $text = @(
        $List.Reference.Keys | Sort-Object | ForEach-Object { "$_=$($List.Reference[$_])" }
        foreach ($bad in $List.BadModules) { ($bad.Keys | Sort-Object | ForEach-Object { "$_=$($bad[$_])" }) -join ';' }
        $List.Names.Exports.Keys | Sort-Object | ForEach-Object { "$_=$($List.Names.Exports[$_] -join ',')" }
        $List.Products
    ) -join "`n"
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

function Test-Adapters([string] $Root, [hashtable] $List, [string[]] $Files) {
    foreach ($file in $Files) {
        if ($List.AdapterFolders.Where({ $file.StartsWith("$_/", [StringComparison]::Ordinal) }) -and
            $file -cnotin $List.Adapters.Path -and
            !$List.Adapters.Where({ $_.Replacement -and $file.StartsWith("$($_.Replacement)/", [StringComparison]::Ordinal) })) {
            "consumers: no adapter decision for $file"
        }
    }
    $names = @()
    foreach ($row in $List.Adapters) {
        $name = $row.Part ? "$($row.Path) $($row.Part)" : $row.Path
        $names += $name
        $decision = $row.Decision -ceq 'rewrite' ?
            "rewrite|$($row.Owner)|$($row.ClosedBy)|$($row.Replacement)|$($row.State)" : $row.Decision
        if (!$frozenAdapters.ContainsKey($name)) { "consumers: adapter decision is not frozen: $name" }
        elseif ($frozenAdapters[$name] -cne $decision) { "consumers: adapter decision, owner or state changed: $name" }
        $exists = Test-Path -LiteralPath "$Root/$($row.Path)" -PathType Leaf
        if ($row.Part -and $exists) {
            $exists = (Get-Code "$Root/$($row.Path)") -cmatch "function $([regex]::Escape($row.Part))\b"
        }
        switch -CaseSensitive ($row.Decision) {
            'shim' { if (!$row.Serves) { "consumers: shim names nothing it serves: $name" }; if (!$exists) { "consumers: adapter is gone: $name" } }
            'keep' { if (!$row.Reason) { "consumers: kept without a reason: $name" }; if (!$exists) { "consumers: adapter is gone: $name" } }
            'rewrite' {
                if ($row.State -ceq 'pending') { if (!$exists) { "consumers: adapter removed before its rewrite was recorded: $name" } }
                elseif ($row.State -cin 'replaced', 'done') {
                    # A rewritten part keeps its file, which then calls the replacement.
                    if ($exists -and !$row.Part) { "consumers: old adapter still beside its replacement: $name" }
                    if (!$row.Replacement -or !(Test-Path -LiteralPath "$Root/$($row.Replacement)")) {
                        "consumers: replacement is missing: $name"
                    }
                    if ($row.State -ceq 'done') { Test-Result $Root $List $row.ClosedBy $row.Result $name }
                } else { "consumers: unknown rewrite state: $name" }
            }
            default { "consumers: no decision for $name" }
        }
    }
    foreach ($name in $frozenAdapters.Keys) { if ($name -cnotin $names) { "consumers: frozen adapter has no decision: $name" } }
    foreach ($id in $requiredChecks) { if ($id -cnotin $List.Heavy.Id) { "consumers: missing closing check $id" } }
    foreach ($id in $frozenBadModules.Keys) {
        $bad = @($List.BadModules | Where-Object Id -ceq $id)
        if (!$bad) { "consumers: missing bad module $id" }
        elseif ($bad.Count -ne 1 -or $bad[0].Message -cne $frozenBadModules[$id]) { "consumers: bad module message changed: $id" }
    }
    foreach ($id in $List.BadModules.Id) { if (!$frozenBadModules.Contains($id)) { "consumers: bad module is not frozen: $id" } }
    foreach ($check in $List.Heavy) {
        if ($check.State -ceq 'passed') { Test-Result $Root $List $check.Id $check.Result $check.Id }
        elseif ($check.State -cne 'not run') { "consumers: unknown state of $($check.Id)" }
    }
}

# What the frozen list still owes R0. A light run with any of these is not an R0 pass.
function Get-OpenWork([hashtable] $List) {
    foreach ($row in $List.Adapters) {
        if ($row.Decision -ceq 'rewrite' -and $row.State -cne 'done') {
            "rewrite $($row.State): $($row.Part ? "$($row.Path) $($row.Part)" : $row.Path)"
        }
    }
    foreach ($check in $List.Heavy) { if ($check.State -cne 'passed') { "$($check.State): $($check.Id)" } }
}

function Expand-Name([string] $Text, [hashtable] $List) {
    foreach ($key in $List.Names.Keys) { if ($List.Names[$key] -is [string]) { $Text = $Text.Replace("{$key}", $List.Names[$key]) } }
    return $Text
}

function Get-AnchorHash([hashtable] $List) {
    $text = ($List.Anchors | ForEach-Object { "$($_.What)`t$($_.File)`t$($_.Text)" }) -join "`n"
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

# Compares two sets and names each side's extras.
function Compare-Names([string[]] $Found, [string[]] $Listed, [string] $What, [string] $Where) {
    foreach ($name in $Found) { if ($name -cnotin $Listed) { "consumers: unlisted $What $name" } }
    foreach ($name in $Listed) { if ($name -cnotin $Found) { "consumers: listed $What is not in ${Where}: $name" } }
}

# Every number and every field of every case, in listed order.
function Get-ScenarioHash([hashtable] $List) {
    $link = $List.Network
    $text = @(
        $link.Origin, $link.Seed, $link.DeclaredBeforeRun
        foreach ($name in 'Average', 'Impaired') { "$name $($link[$name].OneWayMs) $($link[$name].JitterMs) $($link[$name].LossPercent)" }
        foreach ($case in $List.Scenarios) {
            ('Id', 'Name', 'Check', 'Stage', 'Owner', 'Source', 'Setup', 'Action', 'Expect', 'MustFail' | ForEach-Object { "$($case[$_])" }) -join "`t"
        }
    ) -join "`n"
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

function Get-ScopeHash([hashtable] $List) {
    $folders = @($List.Consumers.Path) + @($List.Adapters.Path) | Where-Object { $_ -and $_.EndsWith('/') } | Sort-Object -CaseSensitive
    $text = @(
        "search $($List.Names.Search)"
        "symbol $($List.Names.SymbolPattern)"
        "retired $($List.Names.Retired)"
        "excluded $(@($List.Excluded.Path | Sort-Object -CaseSensitive) -join ',')"
        "adapter folders $(@($List.AdapterFolders | Sort-Object -CaseSensitive) -join ',')"
        "folder rows $($folders -join ',')"
    ) -join "`n"
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

function Remove-PowerShellComments([string] $Text) {
    $tokens = $errors = $null
    $null = [Management.Automation.Language.Parser]::ParseInput($Text, [ref] $tokens, [ref] $errors)
    # Comments inside an expandable string's subexpressions are nested in that string's token.
    $pending = [Collections.Generic.Stack[object]]::new([object[]] @($tokens))
    $comments = while ($pending.Count) {
        $token = $pending.Pop()
        if ($token.Kind -eq 'Comment') { $token.Extent }
        elseif ($token -is [Management.Automation.Language.StringExpandableToken]) {
            foreach ($nested in @($token.NestedTokens)) { if ($nested) { $pending.Push($nested) } }
        }
    }
    foreach ($comment in $comments | Sort-Object StartOffset -Descending) {
        $Text = $Text.Remove($comment.StartOffset, $comment.EndOffset - $comment.StartOffset).Insert($comment.StartOffset, ' ')
    }
    return $Text
}

# A source without its comments, so that commented-out code satisfies nothing. Strings are
# matched first and kept, since they may hold comment marks. Limit: an anchor inside a plain
# string, or in code switched off by `#if 0` or `cfg`, still counts.
function Get-Code([string] $Path) {
    $text = [string](Get-Content -LiteralPath $Path -Raw)
    # PowerShell's own parser decides what is a comment there.
    if ([IO.Path]::GetExtension($Path) -match '^\.ps(d|m)?1$') { return Remove-PowerShellComments $text }
    $line = '//[^\n]*'
    $block = '/\*[\s\S]*?\*/'
    $strings = '"(?:\\[\s\S]|[^"\\])*"', '''(?:\\.|[^''\\\n])'''
    switch -Regex ([IO.Path]::GetExtension($Path)) {
        '^\.rs$' {
            $strings = @('r(?<hash>#*)"[\s\S]*?"\k<hash>') + $strings
            # Rust block comments nest.
            $block = '/\*(?>/\*(?<depth>)|\*/(?<-depth>)|(?!/\*|\*/)[\s\S])*(?(depth)(?!))\*/'
        }
        '^\.cs$' { $strings = @('@"(?:""|[^"])*"') + $strings }
        '^\.(c|h|cpp|mjs|js)$' { }
        '^\.s$' { $line = '(?:#|//)[^\n]*' }
        '^\.toml$' { $strings = '"(?:\\.|[^"\\\n])*"', '''[^''\n]*'''; $line = '#[^\n]*'; $block = '(?!)' }
        '^\.(lua|luau)$' {
            $strings = '"(?:\\.|[^"\\\n])*"', '''(?:\\.|[^''\\\n])*''', '\[(?<level>=*)\[[\s\S]*?\]\k<level>\]'
            $line = '--(?!\[=*\[)[^\n]*'
            $block = '--\[(?<mark>=*)\[[\s\S]*?\]\k<mark>\]'
        }
        default { return $text }
    }
    $pattern = "(?<comment>$block|$line)|(?<string>$($strings -join '|'))"
    return [regex]::Replace($text, $pattern, { param($match) $match.Groups['comment'].Success ? ' ' : $match.Value })
}

# Entry points, startup paths, names and worker vectors, read from the sources that hold them.
function Test-Anchors([string] $Root, [hashtable] $List) {
    if ((Get-AnchorHash $List) -cne $anchorHash) { 'consumers: the anchor list differs from the one the check holds' }
    $text = @{}
    foreach ($anchor in $List.Anchors) {
        $file = "$Root/$($anchor.File)"
        if (!$text.ContainsKey($file)) {
            $text[$file] = (Test-Path -LiteralPath $file) ? ((Get-Code $file) -replace '\s') : ''
        }
        if (!$text[$file].Contains((Expand-Name $anchor.Text $List) -replace '\s', [StringComparison]::Ordinal)) {
            "consumers: $($anchor.What) is gone from $($anchor.File)"
        }
    }
}

function Test-Surfaces([string] $Root, [hashtable] $List) {
    $constant = [regex]::Escape($List.Names.Constant)
    $abi = Get-Code "$Root/sdk/abi/abi.h"
    Compare-Names @([regex]::Matches($abi, "\b${constant}_([A-Z0-9_]+)\s*=\s*(\d+)") |
        ForEach-Object { "$($_.Groups[1].Value)=$($_.Groups[2].Value)" }) $List.Constants 'constant' 'sdk/abi/abi.h'

    $reactor = Get-Code "$Root/sdk/runtimes/dotnet/reactor.c"
    Compare-Names @([regex]::Matches($reactor, 'resolve\(bridge,\s*"(\w+)",\s*(\d+),\s*MONO_TYPE_(\w+)') |
        ForEach-Object { "$($_.Groups[1].Value) $($_.Groups[2].Value) $($_.Groups[3].Value -ceq 'I4' ? 'int' : $_.Groups[3].Value.ToLowerInvariant())" }) `
        $List.Bridge 'Bridge method' 'sdk/runtimes/dotnet/reactor.c'
    $bridge = Get-Code "$Root/sdk/languages/csharp/Bridge.cs"
    Compare-Names @([regex]::Matches($bridge, 'public static (int|void) (\w+)\(([^)]*)\)') | ForEach-Object {
            "$($_.Groups[2].Value) $($_.Groups[3].Value ? $_.Groups[3].Value.Split(',').Count : 0) $($_.Groups[1].Value)" }) `
        $List.Bridge 'Bridge method' 'sdk/languages/csharp/Bridge.cs'

    # wasi.rs supplies the Luau imports, returns, then adds the .NET ones.
    $wasi = Get-Code "$Root/game/runtime/addon-worker/src/guest/wasi.rs"
    $start = $wasi.IndexOf('pub(super) fn attach', [StringComparison]::Ordinal)
    $parts = @($wasi.Substring([Math]::Max($start, 0)) -split 'if profile == Profile::Luau \{')
    $profiles = 'luau', 'dotnet'
    if ($start -lt 0 -or $parts.Count -ne 2) { 'consumers: cannot read the WASI profiles in wasi.rs' }
    else {
        foreach ($index in 0..1) {
            Compare-Names @([regex]::Matches($parts[$index], '(?:WASI,\s*|[\[,]\s*)"([a-z]+_[a-z_]+)"|^\s*"([a-z]+_[a-z_]+)",', 'Multiline') |
                ForEach-Object { $_.Groups[1].Value + $_.Groups[2].Value } | Where-Object { $_ -cne 'wasi_snapshot_preview1' } | Sort-Object -Unique) `
                $List.Wasi[$profiles[$index]] "$($profiles[$index]) WASI import" 'wasi.rs'
        }
    }
}

# The guest products: each frozen language has its current movement package and target.
function Test-Products([string] $Root, [hashtable] $List, [hashtable] $Inventory) {
    $targets = (Import-PowerShellDataFile -LiteralPath "$Root/tools/addons/catalog.psd1").Targets
    $found = foreach ($package in $Inventory.Packages | Where-Object State -eq 'current') {
        $target = $targets | Where-Object Id -ceq $package.Language
        "$($package.Language) $($target.Profile)$($target.Profile -ceq 'direct' ? '' : " $($target.File)")"
    }
    Compare-Names @($found) $List.Products 'product' 'the inventory'
    if ($List.Products.Count -ne 9) { "consumers: $($List.Products.Count) products, expected 9" }
}

function Test-Exports([string] $Root, [hashtable] $List, [string[]] $Files) {
    $listed = @($List.Names.Exports.Values | ForEach-Object { $_ } | Where-Object { $_ -cmatch $List.Names.SymbolPattern } | Sort-Object -Unique -CaseSensitive)
    $found = foreach ($file in $Files) {
        if ($file -cmatch '^(markdowns|documents|tools/tests)/|\.md$') { continue }
        foreach ($match in [regex]::Matches([string](Get-Content -LiteralPath "$Root/$file" -Raw), "$($List.Names.SymbolPattern)|$($List.Names.Retired)")) {
            $match.Value
        }
    }
    $found = @($found | Sort-Object -Unique -CaseSensitive)
    foreach ($name in $found) { if ($name -cmatch $List.Names.Retired) { "consumers: retired name $name" } }
    $found = @($found | Where-Object { $_ -cnotmatch $List.Names.Retired })
    foreach ($name in $found) { if ($name -cnotin $listed) { "consumers: unlisted export $name" } }
    foreach ($name in $listed) { if ($name -cnotin $found) { "consumers: listed export not in source: $name" } }
}

# The C# payload must not change with the Git commit. A commented-out setting does not count.
function Test-RevisionSetting([string] $Path) {
    (Get-Code $Path) -cmatch '(?s)\$argsBuild = @\([^)]*\n\s*''-p:IncludeSourceRevisionInInformationalVersion=false'''
}

function Test-Retired([string] $Root, [string[]] $Files) {
    $lists = [ordered]@{
        'tools/addons/catalog.psd1' = { param($data) $data.Targets.Id }
        'tools/tests/expected.psd1' = { param($data) $data.Languages }
    }
    foreach ($path in $lists.Keys) {
        if (!(Test-Path -LiteralPath "$Root/$path")) { continue }
        foreach ($id in & $lists[$path] (Import-PowerShellDataFile -LiteralPath "$Root/$path")) {
            if ($id -in $retiredTargets) { "consumers: retired language is back in ${path}: $id" }
        }
    }
    foreach ($file in $Files) {
        if ($retiredFolders.Where({ $file.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) })) {
            "consumers: retired consumer is back: $file"
        } elseif ($file -cnotmatch '^(markdowns|documents|tools/tests)/|\.md$' -and $file -cnotin $retiredNamedIn -and
            [string](Get-Content -LiteralPath "$Root/$file" -Raw) -match $retiredNames) {
            "consumers: retired consumer named in $file"
        }
    }
}

# Fixture register: every row as frozen, each link with a real heading.
function Test-Register([string] $Root, [hashtable] $List, [string[]] $Frozen) {
    $folder = "$Root/markdowns/plan/coverage"
    $section = $null
    $rows = [Collections.Generic.Dictionary[string, string[]]]::new([StringComparer]::Ordinal)
    $headings = @{}
    foreach ($line in Get-Content -LiteralPath "$folder/fixtures.md") {
        if ($line -cmatch '^## (Scene|Project|Validation)') {
            $section = @{ Scene = 'Scene'; Project = 'Support'; Validation = 'Validation' }[$Matches[1]]
        }
        if ($line -cnotmatch '^\| E\d') { continue }
        $cells = @($line.Split('|') | ForEach-Object Trim)
        $source = $cells[2].Replace('`', '')
        if ($rows.ContainsKey($source)) { "consumers: register repeats $source"; continue }
        $links = [regex]::Matches($cells[3], '\[([^\]]+)\]\(([^)#]+)#([^)]+)\)')
        foreach ($link in $links) {
            $target = "$folder/$($link.Groups[2].Value)"
            if (!$headings.ContainsKey($target)) {
                $headings[$target] = @(Get-Content -LiteralPath $target | Where-Object { $_.StartsWith('#') } | ForEach-Object {
                    ($_ -replace '^#+ ', '').ToLowerInvariant() -replace '[^a-z0-9 _-]', '' -replace ' ', '-'
                })
            }
            if ($link.Groups[3].Value -cnotin $headings[$target]) { "consumers: register links to a missing heading for $source" }
        }
        $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
            [Text.Encoding]::UTF8.GetBytes($cells[4]))).Substring(0, 16).ToLowerInvariant()
        $checks = ($links | ForEach-Object { "$($_.Groups[1].Value)=$(Split-Path -Leaf $_.Groups[2].Value)#$($_.Groups[3].Value)" }) -join ','
        $rows[$source] = $section, $cells[1], $checks, $hash
    }
    $known = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($row in $Frozen) {
        $field = $row.Split(';')
        $source = $field[2]
        [void]$known.Add($source)
        if (!$rows.ContainsKey($source)) { "consumers: register row is missing: $source"; continue }
        $now = $rows[$source]
        if ($now[0] -cne $field[0] -or $now[1] -cne $field[1]) { "consumers: register section or group changed for $source" }
        if ($now[2] -cne $field[3]) { "consumers: register checks changed for $source" }
        if ($now[3] -cne $field[4]) { "consumers: register disposition changed for $source" }
    }
    foreach ($source in $rows.Keys) { if (!$known.Contains($source)) { "consumers: register row is not frozen: $source" } }
    foreach ($key in $registerRows.Keys) {
        $count = @($rows.Values | Where-Object { $_[0] -ceq $key }).Count
        if ($count -ne $registerRows[$key]) { "consumers: register $key has $count rows, expected $($registerRows[$key])" }
    }
    if ((Get-ScenarioHash $List) -cne $scenarioHash) { 'consumers: the scenario cases differ from the ones the check holds' }
    foreach ($name in $requiredScenarios) {
        if ($name -cnotin $List.Scenarios.Name) { "consumers: scenario $name is not mapped" }
    }
    foreach ($id in $requiredCases) {
        if (@($List.Scenarios | Where-Object Id -ceq $id).Count -ne 1) { "consumers: scenario case $id is not listed exactly once" }
    }
    foreach ($case in $List.Scenarios) {
        if ($case.Id -cnotin $requiredCases) { "consumers: scenario case $($case.Id) is not one of the frozen cases" }
        foreach ($field in $caseFields) {
            if (!"$($case[$field])".Trim()) { "consumers: scenario case $($case.Id) has no $field" }
        }
        if ($case.Stage -notin 1, 3) { "consumers: scenario case $($case.Id) has no stage that runs R4" }
    }
    foreach ($scenario in $List.Scenarios) {
        if (!$rows.ContainsKey($scenario.Source) -or $rows[$scenario.Source][2] -cnotmatch "(^|,)$([regex]::Escape($scenario.Check))=") {
            "consumers: scenario $($scenario.Name) has no register row for $($scenario.Check)"
        }
    }
}

# The archive and every comparison stay outside deliverables.
function Test-Kept([string] $Root, [hashtable] $List, [string[]] $Files) {
    foreach ($folder in 'old', '.data') {
        if ($folder -cnotin $List.Kept.Ignored) { "consumers: $folder/ is not listed as ignored" }
        git -C $Root check-ignore -q --no-index "$folder/probe"
        if ($LASTEXITCODE) { "consumers: Git does not ignore $folder/" }
        foreach ($file in @(git -C $Root ls-files --cached -- $folder)) { "consumers: kept material is tracked: $file" }
    }
    foreach ($place in @($List.Kept.Archive) + @($List.Kept.Comparisons)) {
        if ($List.Kept.Deliverables.Where({ $place.StartsWith($_, [StringComparison]::Ordinal) })) {
            "consumers: kept inside a deliverable: $place"
        }
    }
}

# Every light R0 finding. Passing shows the inventory is complete, not that any consumer works.
function Compare-Consumers([string] $Root, [hashtable] $List, [hashtable] $Inventory) {
    $Root = [IO.Path]::GetFullPath($Root)
    $files = @(Get-CheckoutFiles $Root)
    if (!$files) { return 'consumers: the checkout lists no files' }
    if ((Get-ScopeHash $List) -cne $scopeHash) { 'consumers: the search scope differs from the one the check holds' }
    Test-Consumers $Root $List $Inventory $files
    Test-Adapters $Root $List $files
    Test-Exports $Root $List $files
    Test-Retired $Root $files
    Test-Anchors $Root $List
    Test-Surfaces $Root $List
    Test-Products $Root $List $Inventory
    Test-Kept $Root $List $files
    Test-Register $Root $List (Import-PowerShellDataFile -LiteralPath "$Root/tools/tests/register.psd1").Rows
    foreach ($record in $Inventory.Packages | Where-Object State -eq 'current') { Test-Package $Root $record $Inventory }
    foreach ($record in $Inventory.Experiences | Where-Object State -eq 'current') { Test-Experience $Root $record }
}
