#Requires -Version 7.2
# R0: checks the checkout, then breaks disposable copies and requires the exact findings.
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/consumers.ps1"
. "$toolsDirectory/workspace.ps1"

$liveList = Get-ConsumerList
$liveInventory = Get-Inventory
Resolve-ConsumerResult $root $liveList $liveInventory
$problems = @(Compare-Consumers $root $liveList $liveInventory)
if ($problems) { throw "R0 findings:`n$($problems -join "`n")" }

$fixtureParent = Join-Path $root '.data/tmp'
if ([IO.Directory]::CreateDirectory($fixtureParent).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Refusing a linked fixture parent: $fixtureParent"
}
$fixture = Join-Path $fixtureParent "r0-$([guid]::NewGuid().ToString('N'))"
if (Test-Path -LiteralPath $fixture) { throw "Fixture already exists: $fixture" }
[void][IO.Directory]::CreateDirectory($fixture)
$sources = @(Get-CheckoutFiles $root)

function New-Copy([string] $Case) {
    $copy = "$fixture/$Case"
    foreach ($source in $sources) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$source"))
        [IO.File]::Copy("$root/$source", "$copy/$source")
    }
    git -C $copy init -q
    if ($LASTEXITCODE) { throw 'git init failed' }
    return $copy
}

function Edit-File([string] $Path, [string] $Old, [string] $New) {
    $text = Get-Content -LiteralPath $Path -Raw
    if (!$text.Contains($Old)) { throw "Fixture edit found nothing in ${Path}: $Old" }
    Set-Content -LiteralPath $Path -Value $text.Replace($Old, $New) -NoNewline
}

$changedScenarios = 'consumers: the scenario cases differ from the ones the check holds'

function Assert-Findings([object[]] $Actual, [string[]] $Expected) {
    $got = @($Actual | Where-Object { $_ } | Sort-Object -Unique) -join "`n"
    $want = @($Expected | Sort-Object -Unique) -join "`n"
    if ($got -cne $want) { throw "expected:`n$want`nfound:`n$got" }
}

# Inherited closure rows use only a local synthetic receipt. Refresh it for
# each scratch comparison so an unrelated mutation tests its own finding.
# A receipt under test uses a separate path and keeps its original inputs.
$controlResult = '.data/consumers-control/result.json'

function New-ControlList {
    $list = Get-ConsumerList
    foreach ($row in $list.Heavy | Where-Object State -ceq 'passed') { $row.Result = $controlResult }
    foreach ($row in $list.Adapters | Where-Object State -ceq 'done') { $row.Result = $controlResult }
    return $list
}

function Get-Findings([string] $Copy, [hashtable] $List) {
    $checks = @($List.Heavy | Where-Object Result -ceq $controlResult | ForEach-Object Id)
    $checks += @($List.Adapters | Where-Object Result -ceq $controlResult | ForEach-Object ClosedBy)
    if ($checks.Count) {
        New-Result $Copy $checks $List $controlResult | Out-Null
    }
    Compare-Consumers $Copy $List (Get-Inventory)
}
function Get-Row([object[]] $Rows, [string] $Path) { $Rows | Where-Object Path -ceq $Path }

# A module that exports each name as function 0. Only the export section matters here.
function New-Module([string[]] $Names) {
    $section = [Collections.Generic.List[byte]]::new()
    $section.Add($Names.Count)
    foreach ($name in $Names) {
        $section.Add($name.Length)
        $section.AddRange([Text.Encoding]::ASCII.GetBytes($name))
        $section.AddRange([byte[]](0, 0))
    }
    $length = $section.Count -lt 128 ? @($section.Count) : @((($section.Count -band 127) -bor 128), ($section.Count -shr 7))
    return [byte[]](@(0, 97, 115, 109, 1, 0, 0, 0, 7) + $length + $section.ToArray())
}

# A receipt as consumers-built writes it, over the copy's own inputs.
function New-Result([string] $Copy, [string[]] $Checks, [hashtable] $List,
    [string] $Name = "markdowns/result-$($Checks[0])/result.json") {
    $paths = 'Cargo.lock', 'addons', 'game', 'sdk', 'tools'
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$Copy/$name"))
    @{ subject = 'workspace/consumers-built'; result = 'pass'; checks = $Checks; inputPaths = $paths
        inputs = Get-InputHashes $Copy $paths; expected = Get-ExpectedHash $List } | ConvertTo-Json | Set-Content -LiteralPath "$Copy/$name"
    return $name
}

# Exercise the live selector on dummy receipts independently of literal result controls.
function Test-ConsumerResultResolution([string] $Copy) {
    $inventory = Get-Inventory
    $list = Get-ConsumerList
    $subject = 'workspace/consumers-built'
    $rows = @($list.Heavy) + @($list.Adapters | Where-Object Decision -ceq 'rewrite')
    foreach ($row in $list.Heavy) { $row.State = 'passed' }
    foreach ($row in $list.Adapters | Where-Object Decision -ceq 'rewrite') { $row.State = 'done' }
    foreach ($row in $rows) { $row.Result = $subject }

    function Assert-Resolution([string] $Case, [string] $Result, [string] $Refusal = '') {
        $trial = $list | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable
        if ($Case -ceq 'open') { $trial.Heavy[0].State = 'not run' }
        $finding = ''
        try { Resolve-ConsumerResult $Copy $trial $inventory 6>$null }
        catch { $finding = $_.Exception.Message }
        if ($finding -cne $Refusal) {
            throw "receipt control ${Case}: expected '$Refusal', found '$finding'"
        }
        $trialRows = @($trial.Heavy) + @($trial.Adapters | Where-Object Decision -ceq 'rewrite')
        if ($trialRows.Count -ne 10 -or @($trialRows | Where-Object Result -cne $Result).Count) {
            throw "receipt control ${Case}: unexpected or partial result binding"
        }
    }

    Assert-Resolution 'open' $subject
    Assert-Resolution 'absent' $subject 'consumers: run consumers-built first'

    # Get-CheckoutFiles omits engine. Give tree identity an empty local input.
    [void][IO.Directory]::CreateDirectory("$Copy/engine")
    $paths = @(Get-LayoutInputs $inventory)
    $checks = @(($inventory.Suites | Where-Object Id -ceq 'consumers-built').Cases)
    $target = (Import-PowerShellDataFile -LiteralPath "$Copy/tools/windows/rust.psd1").Target
    $older = '2026-01-01_00-00-00-z'
    $newer = '2026-01-01_00-00-00_02-a'
    $validation = ".data/validation/$subject"
    $oldResult = "$validation/$older/result.json"
    $newResult = "$validation/$newer/result.json"
    $receipt = @{
        subject = $subject
        run = $older
        startedAt = '2026-01-01T00:00:00.0000000Z'
        finishedAt = '2026-01-01T00:00:01.0000000Z'
        source = @{ commit = 'a' * 40; target = $target }
        build = @{ target = $target }
        command = @('tools/wreckshop.ps1', 'consumers-built')
        result = 'pass'
        exitCode = 0
        checks = $checks
        counts = @{ expected = 7; executed = 7; passed = 7; failed = 0; skipped = 0 }
        skipped = @()
        inputPaths = $paths
        inputs = Get-InputHashes $Copy $paths
        expected = Get-ExpectedHash $list
    }
    [void][IO.Directory]::CreateDirectory("$Copy/$validation/$older")
    $receipt | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath "$Copy/$oldResult"
    Assert-Resolution 'older pass' $oldResult

    [void][IO.Directory]::CreateDirectory("$Copy/.data/logs/$subject/$newer")
    Assert-Resolution 'newer incomplete' $subject 'consumers: newest consumers-built receipt missing or unreadable'
    [void][IO.Directory]::CreateDirectory("$Copy/$validation/$newer")
    $receipt.run = $newer
    $valid = $receipt | ConvertTo-Json -Depth 10

    $wrongIdentity = 'consumers: mismatched consumers-built run, source or target'
    $wrongResults = 'consumers: newest consumers-built run did not pass all seven checks'
    $mutations = [ordered]@{
        'newer failed' = { $bad.result = 'fail'; $bad.exitCode = 1 }
        'wrong run' = { $bad.run = $older }
        'wrong subject' = { $bad.subject = 'workspace/consumers' }
        'wrong target' = { $bad.build.target = 'other-target' }
        'wrong scope' = { $bad.inputPaths = @($bad.inputPaths | Where-Object { $_ -cne 'engine' }) }
        'wrong count' = { $bad.counts.executed = 6 }
        'duplicate check' = { $bad.checks[0] = $bad.checks[1] }
        'wrong expected digest' = { $bad.expected = '0' * 64 }
        'stale input' = { $bad.inputs['game/main.rs'] = '0' * 64 }
    }
    $refusals = @{
        'newer failed' = $wrongResults
        'wrong run' = $wrongIdentity
        'wrong subject' = $wrongIdentity
        'wrong target' = $wrongIdentity
        'wrong scope' = 'consumers: consumers-built input coverage differs from the launcher'
        'wrong count' = $wrongResults
        'duplicate check' = $wrongResults
        'wrong expected digest' = 'consumers: workspace/consumers-built names a result for other expected values'
        'stale input' = 'consumers: workspace/consumers-built names a result that is stale: game/main.rs'
    }
    foreach ($case in $mutations.Keys) {
        $bad = $valid | ConvertFrom-Json -AsHashtable
        & $mutations[$case]
        $bad | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath "$Copy/$newResult"
        Assert-Resolution $case $subject $refusals[$case]
    }
    Set-Content -LiteralPath "$Copy/$newResult" -Value $valid
    Assert-Resolution 'newer pass' $newResult
}

$register = 'markdowns/plan/coverage/fixtures.md'
$source = 'egp-project/demos/egp_demo/egp_demo.tscn'
$firstRow = '| E474 | `egp-project/demos/egp_demo/egp_demo.tscn` |'
function Get-RegisterLine([string] $Copy) {
    (Get-Content -LiteralPath "$Copy/$register" | Where-Object { $_.StartsWith($firstRow) })
}

$cases = [ordered]@{
    'positive-control' = { param($copy, $list)
        Assert-Findings (Get-Findings $copy $list) @() }
    'register-row-removed' = { param($copy, $list)
        Edit-File "$copy/$register" (Get-RegisterLine $copy) ''
        Assert-Findings (Get-Findings $copy $list) @(
            "consumers: register row is missing: $source"
            'consumers: register Scene has 47 rows, expected 48') }
    'register-row-removed-both' = { param($copy, $list)
        Edit-File "$copy/$register" (Get-RegisterLine $copy) ''
        $frozen = "$copy/tools/tests/register.psd1"
        Set-Content -LiteralPath $frozen -Value (Get-Content -LiteralPath $frozen | Where-Object { !$_.Contains(";$source;") })
        Assert-Findings (Get-Findings $copy $list) 'consumers: register Scene has 47 rows, expected 48' }
    'register-row-duplicated' = { param($copy, $list)
        $line = Get-RegisterLine $copy
        Edit-File "$copy/$register" $line "$line`n$line"
        Assert-Findings (Get-Findings $copy $list) "consumers: register repeats $source" }
    'register-disposition-empty' = { param($copy, $list)
        Edit-File "$copy/$register" 'Recreate the interaction and instanced drone blend as a public package with WESL. No host gameplay script.' ''
        Assert-Findings (Get-Findings $copy $list) "consumers: register disposition changed for $source" }
    'register-anchor-broken' = { param($copy, $list)
        $line = Get-RegisterLine $copy
        Edit-File "$copy/$register" $line $line.Replace('#graphics', '#graphic')
        Assert-Findings (Get-Findings $copy $list) @(
            "consumers: register links to a missing heading for $source"
            "consumers: register checks changed for $source") }
    'consumer-new-file' = { param($copy, $list)
        Set-Content -LiteralPath "$copy/tools/new-reader.ps1" -Value "# reads movement-rust"
        Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted consumer tools/new-reader.ps1' }
    'consumer-file-deleted' = { param($copy, $list)
        Remove-Item -LiteralPath "$copy/tools/website/build.ps1"
        Assert-Findings (Get-Findings $copy $list) 'consumers: listed path is gone: tools/website/build.ps1' }
    'consumer-row-removed' = { param($copy, $list)
        $list.Consumers = @($list.Consumers | Where-Object Id -cne 'C09')
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: missing required consumer C09'
            'consumers: unlisted consumer xmake.lua') }
    'consumer-note-empty' = { param($copy, $list)
        (Get-Row $list.Consumers 'xmake.lua').Note = ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: no disposition for xmake.lua' }
    'fixture-unowned-file' = { param($copy, $list)
        Set-Content -LiteralPath "$copy/addons/rust/movement/shared/src/stray.rs" -Value '// stray'
        Assert-Findings (Get-Findings $copy $list) 'inventory: unexpected file addons/rust/movement/shared/src/stray.rs' }
    'adapter-new-file' = { param($copy, $list)
        Set-Content -LiteralPath "$copy/sdk/runtimes/luau/more.c" -Value '// more'
        Assert-Findings (Get-Findings $copy $list) 'consumers: no adapter decision for sdk/runtimes/luau/more.c' }
    'adapter-decision-empty' = { param($copy, $list)
        (Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp').Decision = ''
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: adapter decision, owner or state changed: sdk/runtimes/luau/adapter.cpp'
            'consumers: no decision for sdk/runtimes/luau/adapter.cpp') }
    'adapter-api-empty' = { param($copy, $list)
        (Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp').Serves = ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: shim names nothing it serves: sdk/runtimes/luau/adapter.cpp' }
    'adapter-removed-early' = { param($copy, $list)
        (Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs').State = 'pending'
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: adapter decision, owner or state changed: tools/addons/dotnet/pack.mjs'
            'consumers: adapter removed before its rewrite was recorded: tools/addons/dotnet/pack.mjs') }
    'adapter-old-kept' = { param($copy, $list)
        Set-Content -LiteralPath "$copy/tools/addons/dotnet/pack.mjs" -Value ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: old adapter still beside its replacement: tools/addons/dotnet/pack.mjs' }
    'scenario-unmapped' = { param($copy, $list)
        $list.Scenarios = @($list.Scenarios | Where-Object Name -cne 'rejoin')
        Assert-Findings (Get-Findings $copy $list) @(@('consumers: scenario rejoin is not mapped', $changedScenarios) +
            @(1..7 | ForEach-Object { "consumers: scenario case R4-REJOIN-0$_ is not listed exactly once" })) }
    'scenario-case-missing' = { param($copy, $list)
        $list.Scenarios = @($list.Scenarios | Where-Object Id -cne 'R4-REJOIN-02')
        Assert-Findings (Get-Findings $copy $list) 'consumers: scenario case R4-REJOIN-02 is not listed exactly once', $changedScenarios }
    'scenario-case-repeated' = { param($copy, $list)
        $list.Scenarios = @($list.Scenarios) + @($list.Scenarios | Where-Object Id -ceq 'R4-IDENTITY-01')
        Assert-Findings (Get-Findings $copy $list) 'consumers: scenario case R4-IDENTITY-01 is not listed exactly once', $changedScenarios }
    'scenario-case-incomplete' = { param($copy, $list)
        $case = $list.Scenarios | Where-Object Id -ceq 'R4-IMPAIRMENT-02'
        foreach ($field in 'Setup', 'Action', 'Expect', 'MustFail', 'Owner') {
            $keep = $case[$field]
            $case[$field] = ' '
            Assert-Findings (Get-Findings $copy $list) "consumers: scenario case R4-IMPAIRMENT-02 has no $field", $changedScenarios
            $case[$field] = $keep
        }
        $case.Stage = 2
        Assert-Findings (Get-Findings $copy $list) 'consumers: scenario case R4-IMPAIRMENT-02 has no stage that runs R4', $changedScenarios }
    'scenario-texts-replaced' = { param($copy, $list)
        foreach ($case in $list.Scenarios) { foreach ($field in 'Setup', 'Action', 'Expect', 'MustFail', 'Owner') { $case[$field] = 'x' } }
        Assert-Findings (Get-Findings $copy $list) $changedScenarios }
    'scenario-texts-swapped' = { param($copy, $list)
        $from = $list.Scenarios | Where-Object Id -ceq 'R4-IDENTITY-01'
        $to = $list.Scenarios | Where-Object Id -ceq 'R4-REJOIN-01'
        foreach ($field in 'Setup', 'Action', 'Expect', 'MustFail') { $to[$field] = $from[$field] }
        Assert-Findings (Get-Findings $copy $list) $changedScenarios }
    'scenario-stages-changed' = { param($copy, $list)
        foreach ($case in $list.Scenarios) { $case.Stage = 1 }
        Assert-Findings (Get-Findings $copy $list) $changedScenarios }
    'scenario-group-changed' = { param($copy, $list)
        ($list.Scenarios | Where-Object Id -ceq 'R4-IMPAIRMENT-04').Name = 'rejoin'
        Assert-Findings (Get-Findings $copy $list) $changedScenarios }
    'scenario-number-changed' = { param($copy, $list)
        $list.Network.Impaired.LossPercent = 0
        Assert-Findings (Get-Findings $copy $list) $changedScenarios }
    'export-added' = { param($copy, $list)
        Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value 'int wreck_extra(void);'
        Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted export wreck_extra' }
    'export-renamed' = { param($copy, $list)
        foreach ($file in $sources) {
            if ($file -cmatch '^(markdowns|documents|tools/tests)/|\.md$') { continue }
            $text = [string](Get-Content -LiteralPath "$copy/$file" -Raw)
            if ($text.Contains('wreck_managed_ticks')) {
                Set-Content -LiteralPath "$copy/$file" -Value $text.Replace('wreck_managed_ticks', 'wreck_managed_tocks') -NoNewline
            }
        }
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: unlisted export wreck_managed_tocks'
            'consumers: shim export managed_ticks is gone from sdk/runtimes/dotnet/reactor.c'
            'consumers: worker vectors: managed counters is gone from game/runtime/addon-worker/src/check.rs'
            'consumers: listed export not in source: wreck_managed_ticks') }
    'built-export-extra' = { param($copy, $list)
        Assert-Findings (Compare-BuiltExports 'ok' (New-Module $list.Names.Exports.direct) 'direct' $list) @()
        Assert-Findings (Compare-BuiltExports 'ok' (New-Module $list.Names.Exports.dotnet) 'dotnet' $list) @()
        Assert-Findings (Compare-BuiltExports 'bad' (New-Module 'memory', 'wreck_buffer', 'wreck_exchange', 'wreck_load') 'direct' $list) `
            'consumers: bad exports memory, wreck_buffer, wreck_exchange, wreck_load' }
    'built-bytes-differ' = { param($copy, $list)
        [IO.File]::WriteAllBytes("$copy/new.bin", [byte[]](1, 2, 3))
        $hash = '039058C6F2C0CB492C533B0A4D14EF77CC0F78ABCCCED5287D84A1A2011CFB81'
        Assert-Findings (Compare-Artifact "$copy/new.bin" $hash) @()
        Assert-Findings (Compare-Artifact "$copy/new.bin" '') 'consumers: no frozen reference hash for new.bin'
        [IO.File]::WriteAllBytes("$copy/new.bin", [byte[]](1, 2, 4))
        Assert-Findings (Compare-Artifact "$copy/new.bin" $hash) 'consumers: new.bin differs from its reference' }
    'anchor-removed' = { param($copy, $list)
        $list.Anchors = @($list.Anchors | Select-Object -Skip 1)
        Assert-Findings (Get-Findings $copy $list) 'consumers: the anchor list differs from the one the check holds' }
    'result-current' = { param($copy, $list)
        $row = $list.Heavy | Where-Object Id -ceq 'exports-built'
        $row.State = 'passed'
        $row.Result = New-Result $copy 'exports-built' $list
        # Recording the result edits the list, which must not stale it.
        Add-Content -LiteralPath "$copy/tools/tests/consumers.psd1" -Value '# recorded'
        Assert-Findings (Get-Findings $copy $list) @()
        $reference = $list.Reference['dotnet.wasm']
        $list.Reference['dotnet.wasm'] = 'changed'
        Assert-Findings (Get-Findings $copy $list) 'consumers: exports-built names a result for other expected values'
        $list.Reference['dotnet.wasm'] = $reference
        Add-Content -LiteralPath "$copy/game/main.rs" -Value '// changed'
        Assert-Findings (Get-Findings $copy $list) `
            'consumers: exports-built names a result that is stale: game/main.rs'
        $row.Result = New-Result $copy 'startup-catalog' $list
        Assert-Findings (Get-Findings $copy $list) 'consumers: exports-built names a result that did not pass exports-built' }
    'open-work' = { param($copy, $list)
        $unrun = 'not run: artifacts-current', 'not run: exports-built', 'not run: startup-catalog',
            'not run: startup-worker', 'not run: adapter-bytes', 'not run: validator-refuses', 'not run: no-build-paths'
        $rewrites = 'tools/addons/dotnet/pack.mjs', 'tools/addons/dotnet/validate.mjs',
            'tools/addons/dotnet/build.ps1 Build-ManagedPayload'
        # Exercise open rows even after the real register has closed.
        foreach ($check in $list.Heavy) {
            $check.State = 'not run'
            $check.Remove('Result')
        }
        foreach ($row in $list.Adapters | Where-Object Decision -ceq 'rewrite') {
            $row.State = 'replaced'
            $row.Remove('Result')
        }
        # A replaced adapter stays open until its closing check has a result.
        Assert-Findings (Get-OpenWork $list) @($rewrites.ForEach({ "rewrite replaced: $_" }) + $unrun)
        (Get-Row $list.Adapters 'tools/addons/dotnet/validate.mjs').State = 'pending'
        Assert-Findings (Get-OpenWork $list) @(@("rewrite replaced: $($rewrites[0])", "rewrite pending: $($rewrites[1])",
                "rewrite replaced: $($rewrites[2])") + $unrun) }
    'build-path-planted' = { param($copy, $list)
        $latin = [Text.Encoding]::Latin1
        foreach ($planted in 'D:\work\repo\src\driver.c', 'c:/work/driver.c', 'C:\driver.c',
            '\\buildhost\share\driver.c', '/home/builder/src/driver.c', '/Users/builder/src/driver.c',
            '/mnt/d/work/driver.c', '/c/Users/builder/driver.c', '/root/src/driver.c', 'D:\\work\\repo\\driver.c',
            '\\?\UNC\buildhost\share\driver.c') {
            $expected = "consumers: bad holds a build path $planted"
            Assert-Findings (Test-BuildPaths 'bad' $latin.GetBytes("`0asm`0`0$planted`0")) $expected
            # The same path as UTF-16, starting at an odd byte.
            $wide = [byte[]](@(1) + [Text.Encoding]::Unicode.GetBytes("`0$planted`0"))
            Assert-Findings (Test-BuildPaths 'bad' $wide) $expected
        }
        # A mapped source name, a relative path, a web address and these few chance bytes are not build paths.
        foreach ($clean in 'mono/src/driver.c', '/_/src/Program.cs', 'https://example.com/home/page/', 'R:\Sg|p5rL') {
            Assert-Findings (Test-BuildPaths 'ok' $latin.GetBytes("`0$clean`0")) @()
        } }
    'real-folder-planted' = { param($copy, $list)
        $latin = [Text.Encoding]::Latin1
        # One folder under a drive matches no path shape, so only the folder search finds it.
        foreach ($planted in 'Q:\checkout', 'q:/CHECKOUT', 'Q:\\checkout') {
            Assert-Findings (Test-BuildPaths 'bad' $latin.GetBytes("`0$planted`0") @('Q:\checkout')) `
                "consumers: bad holds a build path $planted"
        }
        Assert-Findings (Test-BuildPaths 'ok' $latin.GetBytes("`0Q:\other`0") @('Q:\checkout')) @()
        # By default the real checkout and profile folders are the ones searched.
        foreach ($folder in (Split-Path -Parent $toolsDirectory), $env:USERPROFILE) {
            if (!(Test-BuildPaths 'bad' $latin.GetBytes("`0$($folder.Replace('\', '/'))`0"))) {
                throw 'a real folder was not found'
            }
        } }
    'real-folder-msys' = { param($copy, $list)
        $latin = [Text.Encoding]::Latin1
        foreach ($flag in '', '-I', '-L') {
            foreach ($planted in '/q/checkout/src', '/Q/Checkout/src', '/cygdrive/q/checkout/src', '/mnt/q/checkout/src') {
                Assert-Findings (Test-BuildPaths 'bad' $latin.GetBytes("`0$flag$planted`0") @('Q:\checkout')) `
                    "consumers: bad holds a build path $planted"
            }
        }
        foreach ($clean in '/r/checkout', 'faq/checkout', '/cygdrive/q/other', '-X/q/checkout', 'a-I/q/checkout') {
            Assert-Findings (Test-BuildPaths 'ok' $latin.GetBytes("`0$clean`0") @('Q:\checkout')) @()
        }
        # The real checkout, as a script running in Git Bash writes it.
        $root = Split-Path -Parent $toolsDirectory
        $msys = "/$($root.Substring(0, 1).ToLowerInvariant())$($root.Substring(2).Replace('\', '/'))"
        if (!(Test-BuildPaths 'bad' $latin.GetBytes("`0$msys`0"))) { throw 'the real checkout was not found' } }
    'commented-powershell' = { param($copy, $list)
        $source = "$copy/probe.ps1"
        $hidden = '$a = $x[0]#gone1', '$b = "x"#gone2', '$c = 1 +#gone3', '&#gone4', 'f', '"$(1 <#gone5#>)"'
        Set-Content -LiteralPath $source -Value ($hidden + '$d = ''#kept1''', '$e = "#kept2"', 'a#kept3')
        $code = Get-Code $source
        if ($code -cmatch 'gone') { throw "a comment still counts: $code" }
        foreach ($text in 'kept1', 'kept2', 'kept3') { if (!$code.Contains($text)) { throw "code was removed: $text" } } }
    'result-name' = { param($copy, $list)
        $row = $list.Heavy | Where-Object Id -ceq 'exports-built'
        $row.State = 'passed'
        $row.Result = (New-Result $copy 'exports-built' $list) + '.tmp'
        Copy-Item -LiteralPath "$copy/$($row.Result -replace '\.tmp$')" -Destination "$copy/$($row.Result)"
        Assert-Findings (Get-Findings $copy $list) "consumers: exports-built names no result.json: $($row.Result)" }
    'retired-consumer-back' = { param($copy, $list)
        $planted = 'addons/javascript/movement/addon.toml', 'addons/typescript/movement/shared/src/addon.ts',
            'sdk/runtimes/quickjs/adapter.c'
        foreach ($file in $planted) {
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$file"))
            Set-Content -LiteralPath "$copy/$file" -Value ''
        }
        Assert-Findings (Test-Retired $copy $planted) @($planted.ForEach({ "consumers: retired consumer is back: $_" }))
        # The whole check reports them too.
        $found = Get-Findings $copy $list
        foreach ($file in $planted) {
            if ("consumers: retired consumer is back: $file" -cnotin $found) { throw "not reported: $file" }
        } }
    'retired-consumer-named' = { param($copy, $list)
        foreach ($name in 'movement-javascript', 'movement-TypeScript', 'QuickJS') {
            Set-Content -LiteralPath "$copy/probe.ps1" -Value "`$x = '$name'"
            Assert-Findings (Test-Retired $copy @('probe.ps1')) 'consumers: retired consumer named in probe.ps1'
        }
        foreach ($crate in 'rquickjs', 'libquickjs-sys') {
            Set-Content -LiteralPath "$copy/probe.ps1" -Value "'$crate'"
            Assert-Findings (Test-Retired $copy @('probe.ps1')) 'consumers: retired consumer named in probe.ps1'
        }
        # TypeScript as AssemblyScript and the website use it.
        Set-Content -LiteralPath "$copy/probe.ps1" -Value "'typescript', 'quickjson'"
        Assert-Findings (Test-Retired $copy @('probe.ps1')) @() }
    'retired-language-target' = { param($copy, $list)
        foreach ($id in 'javascript', 'TypeScript') {
            $catalog = "$copy/tools/addons/catalog.psd1"
            $keep = Get-Content -LiteralPath $catalog -Raw
            Edit-File $catalog "@{ Id = 'luau'; " "@{ Id = '$id'; Profile = 'luau' }`n        @{ Id = 'luau'; "
            Assert-Findings (Test-Retired $copy @()) "consumers: retired language is back in tools/addons/catalog.psd1: $id"
            Set-Content -LiteralPath $catalog -Value $keep -NoNewline
            $expected = "$copy/tools/tests/expected.psd1"
            $keep = Get-Content -LiteralPath $expected -Raw
            Edit-File $expected "Languages = 'rust', " "Languages = 'rust', '$id', "
            Assert-Findings (Test-Retired $copy @()) "consumers: retired language is back in tools/tests/expected.psd1: $id"
            Set-Content -LiteralPath $expected -Value $keep -NoNewline
        } }
    'revision-setting-commented' = { param($copy, $list)
        $source = "$copy/tools/addons/dotnet/build.ps1"
        $keep = Get-Content -LiteralPath $source -Raw
        if (!(Test-RevisionSetting $source)) { throw 'the setting was not found' }
        $line = "'-p:IncludeSourceRevisionInInformationalVersion=false'"
        foreach ($off in "<#`n        $line`n        #>", "# $line", $line.Replace('false', 'true')) {
            Edit-File $source $line $off
            if (Test-RevisionSetting $source) { throw "still passes with: $off" }
            Set-Content -LiteralPath $source -Value $keep -NoNewline
        } }
    'refusal-reason' = { param($copy, $list)
        $shell = (Get-Process -Id $PID).Path
        Assert-Findings (Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'Write-Output "bad tag"; exit 1')) @()
        Assert-Findings (Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'Write-Output "crash"; exit 1')) `
            'consumers: x failed for another reason: crash'
        Assert-Findings (Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'exit 0')) 'consumers: x was accepted' }
    'bad-modules' = { param($copy, $list)
        $module = [byte[]](@(0, 97, 115, 109, 1, 0, 0, 0, 7, 10, 1, 6) + [Text.Encoding]::ASCII.GetBytes('memory') + @(2, 0))
        foreach ($bad in $list.BadModules | Where-Object Id -cin 'wrong-magic', 'truncated', 'memory-renamed') {
            $damaged = New-BadModule $module $bad
            if ([Convert]::ToHexString($damaged) -ceq [Convert]::ToHexString($module)) { throw "$($bad.Id) changed nothing" }
        }
        $list.BadModules = @($list.BadModules | Where-Object Id -cne 'truncated')
        Assert-Findings (Get-Findings $copy $list) 'consumers: missing bad module truncated' }
    'archive-exposed' = { param($copy, $list)
        Edit-File "$copy/.gitignore" '/old/' '/older/'
        [void][IO.Directory]::CreateDirectory("$copy/old")
        Set-Content -LiteralPath "$copy/old/notes.txt" -Value 'x'
        git -C $copy add old/notes.txt
        $list.Kept.Comparisons = @('game/compare/')
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: Git does not ignore old/'
            'consumers: kept material is tracked: old/notes.txt'
            'consumers: kept inside a deliverable: game/compare/') }
    'product-dropped' = { param($copy, $list)
        $list.Products = @($list.Products | Where-Object { $_ -cne 'luau luau addon.luac' })
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: unlisted product luau luau addon.luac'
            'consumers: 8 products, expected 9') }
    # Server's twenty planted faults, review of 27 December 2026.
    'fault-01-bundle-tag' = { param($copy, $list)
        Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" '"WRKD"' '"AAAA"'
        Edit-File "$copy/tools/addons/dotnet/pack/src/bundle.rs" 'b"WRKD"' 'b"BBBB"'
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: bundle tag check is gone from sdk/runtimes/dotnet/reactor.c'
            'consumers: bundle tag writer is gone from tools/addons/dotnet/pack/src/bundle.rs') }
    'fault-02-managed-names' = { param($copy, $list)
        Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" '"Wreck.Managed"' '"Other.Managed"'
        Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" '"Wreck.Addon.dll"' '"Other.Addon.dll"'
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: entry assembly check is gone from sdk/runtimes/dotnet/reactor.c'
            'consumers: managed namespace lookup is gone from sdk/runtimes/dotnet/reactor.c') }
    'fault-03-abi-constant' = { param($copy, $list)
        $abi = "$copy/sdk/abi/abi.h"
        $text = Get-Content -LiteralPath $abi -Raw
        Set-Content -LiteralPath $abi -Value ($text -creplace 'WRECK_CAPACITY(\s*=\s*)64', 'WRECK_LIMIT${1}65') -NoNewline
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: unlisted constant LIMIT=65'
            'consumers: listed constant is not in sdk/abi/abi.h: CAPACITY=64') }
    'fault-04-script-export' = { param($copy, $list)
        Edit-File "$copy/tools/addons/scripts.ps1" ',--export=wreck_load' ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: script runtime export flags is gone from tools/addons/scripts.ps1' }
    'fault-05-worker-flag' = { param($copy, $list)
        Edit-File "$copy/game/runtime/addon-worker/src/main.rs" 'flag == "--check-addon"' 'flag == "--check-guest"'
        Assert-Findings (Get-Findings $copy $list) 'consumers: startup path S3, --check-addon is gone from game/runtime/addon-worker/src/main.rs' }
    'fault-06-generic-consumer' = { param($copy, $list)
        Set-Content -LiteralPath "$copy/tools/scan.ps1" -Value 'Get-ChildItem addons/*/*/addon.toml | ForEach-Object { check-addon $_ }'
        Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted consumer tools/scan.ps1' }
    'fault-07-reader-in-addons' = { param($copy, $list)
        Set-Content -LiteralPath "$copy/addons/collect.ps1" -Value '# reads movement-rust'
        Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted consumer addons/collect.ps1' }
    'fault-08-register-source' = { param($copy, $list)
        Edit-File "$copy/$register" $source 'invented/path.tscn'
        Assert-Findings (Get-Findings $copy $list) @(
            "consumers: register row is missing: $source"
            'consumers: register row is not frozen: invented/path.tscn') }
    'fault-09-register-disposition' = { param($copy, $list)
        Edit-File "$copy/$register" 'Recreate the interaction and instanced drone blend as a public package with WESL. No host gameplay script.' 'TBD'
        Assert-Findings (Get-Findings $copy $list) "consumers: register disposition changed for $source" }
    'fault-10-rewrite-kept' = { param($copy, $list)
        # With the old file back, the relabelled decision is the only fault.
        Set-Content -LiteralPath "$copy/tools/addons/dotnet/pack.mjs" -Value ''
        $row = Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs'
        $row.Decision = 'keep'
        $row.Reason = 'Works.'
        Assert-Findings (Get-Findings $copy $list) 'consumers: adapter decision, owner or state changed: tools/addons/dotnet/pack.mjs' }
    'fault-11-done-with-readme' = { param($copy, $list)
        $expected = foreach ($path in 'tools/addons/dotnet/pack.mjs', 'tools/addons/dotnet/validate.mjs') {
            $row = Get-Row $list.Adapters $path
            $row.State = 'done'
            $row.Replacement = 'README.md'
            $row.Remove('Result')
            "consumers: adapter decision, owner or state changed: $path"
            "consumers: $path names no result"
        }
        Assert-Findings (Get-Findings $copy $list) $expected }
    'fault-12-rewrite-owner' = { param($copy, $list)
        (Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs').Owner = 'Nobody'
        Assert-Findings (Get-Findings $copy $list) 'consumers: adapter decision, owner or state changed: tools/addons/dotnet/pack.mjs' }
    'fault-13-heavy-passed' = { param($copy, $list)
        foreach ($check in $list.Heavy) {
            $check.State = 'passed'
            $check.Remove('Result')
        }
        Assert-Findings (Get-Findings $copy $list) @($list.Heavy | ForEach-Object { "consumers: $($_.Id) names no result" }) }
    'fault-14-shim-to-rewrite' = { param($copy, $list)
        $row = Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp'
        $row.Decision = 'rewrite'
        $row.Owner = 'Tooling & Builds'
        $row.ClosedBy = 'adapter-bytes'
        $row.Replacement = 'tools/addons/dotnet/pack'
        $row.State = 'pending'
        Assert-Findings (Get-Findings $copy $list) 'consumers: adapter decision, owner or state changed: sdk/runtimes/luau/adapter.cpp' }
    'fault-15-bridge-method' = { param($copy, $list)
        Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" 'resolve(bridge, "Ticks", 0, MONO_TYPE_I4);' `
            'resolve(bridge, "Ticks", 0, MONO_TYPE_I4); resolve(bridge, "Missing", 0, MONO_TYPE_I4);'
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: unlisted Bridge method Missing 0 int') }
    'fault-16-wasi-import' = { param($copy, $list)
        $wasi = "$copy/game/runtime/addon-worker/src/guest/wasi.rs"
        $text = Get-Content -LiteralPath $wasi -Raw
        Set-Content -LiteralPath $wasi -Value ($text -creplace '\s*"fd_tell",', '') -NoNewline
        Assert-Findings (Get-Findings $copy $list) 'consumers: listed dotnet WASI import is not in wasi.rs: fd_tell' }
    'fault-17-register-link' = { param($copy, $list)
        $line = Get-RegisterLine $copy
        Edit-File "$copy/$register" $line $line.Replace('#graphics', '#native-and-guest-foundation')
        Assert-Findings (Get-Findings $copy $list) "consumers: register checks changed for $source" }
    'fault-18-unprefixed-export' = { param($copy, $list)
        Assert-Findings (Compare-BuiltExports 'bad' (New-Module ($list.Names.Exports.direct + 'debug_dump')) 'direct' $list) `
            'consumers: bad exports debug_dump, memory, wreck_buffer, wreck_exchange' }
    'fault-19-retired-export' = { param($copy, $list)
        Assert-Findings (Compare-BuiltExports 'bad' (New-Module ($list.Names.Exports.direct + 'egp_buffer')) 'direct' $list) `
            'consumers: bad exports egp_buffer, memory, wreck_buffer, wreck_exchange' }
    # Server's recheck, F1 to F4.
    'commented-anchor' = { param($copy, $list)
        $vectors = "$copy/game/runtime/addon-worker/src/check/cases.rs"
        $start = '1, 15, 2, 0], [48, 2, 17, 3, 41, 7, MINUS_1, MINUS_320, 16, 3, 1, 0]),'
        # A nested comment, which an unnested match would end early.
        Edit-File $vectors $start "/* /* */ $start */"
        Edit-File "$copy/tools/addons/scripts.ps1" "'--target=wasm32-wasip1', '-mexec-model=reactor'" `
            "# '--target=wasm32-wasip1', '-mexec-model=reactor'`n"
        Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" 'API(wreck_exchange)' '// API(wreck_exchange)'
        Edit-File "$copy/sdk/runtimes/dotnet/framework.s" '.globl core_image' '# .globl core_image'
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: shim symbol core_image is gone from sdk/runtimes/dotnet/framework.s'
            'consumers: worker vector: move and contact reply is gone from game/runtime/addon-worker/src/check/cases.rs'
            'consumers: worker vector: move and contact request is gone from game/runtime/addon-worker/src/check/cases.rs'
            'consumers: script reactor build is gone from tools/addons/scripts.ps1'
            'consumers: shim export exchange is gone from sdk/runtimes/dotnet/reactor.c') }
    'scope-narrowed' = { param($copy, $list)
        $changed = 'consumers: the search scope differs from the one the check holds'
        $edits = @(
            { param($l) $l.Names.Search = 'movement|wreck' }
            { param($l) $l.Excluded += @{ Path = 'tools/'; Reason = 'x' } }
            { param($l) $l.Consumers += @{ Id = 'D99'; Path = 'tools/'; Disposition = 'keep'; Note = 'x' } }
            { param($l) $l.AdapterFolders = @() })
        foreach ($edit in $edits) {
            $narrowed = New-ControlList
            & $edit $narrowed
            if ($changed -cnotin @(Get-Findings $copy $narrowed)) { throw "scope edit passed: $edit" }
        } }
    'bad-message-weakened' = { param($copy, $list)
        $list.BadModules[0].Message = ''
        $list.BadModules[1].Message = 'module'
        Assert-Findings (Get-Findings $copy $list) @(
            "consumers: bad module message changed: $($list.BadModules[0].Id)"
            "consumers: bad module message changed: $($list.BadModules[1].Id)") }
    'failed-receipt' = { param($copy, $list)
        $row = $list.Heavy | Where-Object Id -ceq 'exports-built'
        $row.State = 'passed'
        $row.Result = New-Result $copy 'exports-built' $list
        Edit-File "$copy/$($row.Result)" '"result": "pass"' '"result": "fail"'
        Assert-Findings (Get-Findings $copy $list) "consumers: exports-built names a result that did not pass: $($row.Result)"
        Set-Content -LiteralPath "$copy/$($row.Result)" -Value '{ "subject": "work'
        Assert-Findings (Get-Findings $copy $list) "consumers: exports-built names an unreadable result: $($row.Result)"
        Test-ConsumerResultResolution $copy }
    'hung-program' = { param($copy, $list)
        $shell = (Get-Process -Id $PID).Path
        $found = @(Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'Start-Sleep 60') 3)
        if ($found.Count -ne 1 -or $found[0] -cnotmatch '^consumers: x failed for another reason: .*did not finish within 3 seconds') {
            throw "a hung program gave: $found"
        }
        # The built checks start no program outside that limit.
        $direct = Select-String -LiteralPath "$copy/tools/tests/consumers-built.ps1" -Pattern '&\s+\$(worker|program|tool)\b'
        if ($direct) { throw "consumers-built calls a program without a limit: $($direct.Line)" } }
    'retired-name' = { param($copy, $list)
        Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value 'int egp_buffer(void);'
        Assert-Findings (Get-Findings $copy $list) 'consumers: retired name egp_buffer' }
    'fault-20-no-memory' = { param($copy, $list)
        Assert-Findings (Compare-BuiltExports 'bad' (New-Module 'wreck_buffer', 'wreck_exchange') 'direct' $list) `
            'consumers: bad exports wreck_buffer, wreck_exchange' }
}

$executed = @()
$failed = @()
try {
    foreach ($name in $cases.Keys) {
        try {
            & $cases[$name] (New-Copy $name) (New-ControlList)
            Write-Output "PASS $name"
        } catch {
            $failed += $name
            Write-Output "FAIL $name"
            Write-Output $_.Exception.Message
        }
        $executed += $name
    }
} finally {
    $item = Get-Item -LiteralPath $fixture
    if ($item.Parent.FullName -ne [IO.Path]::GetFullPath($fixtureParent) -or
        $item.Name -cnotmatch '^r0-[0-9a-f]{32}$' -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to remove unverified fixture: $fixture"
    }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
}

$expected = @((Get-Inventory).Suites | Where-Object Id -ceq 'consumers').Cases
$problems = @(Compare-Cases $expected $executed)
if ($failed -or $problems) { throw "R0 controls failed: $(@($failed) + $problems -join ', ')" }
Write-Output "R0 light checks verified: $($executed.Count) of $($expected.Count) controls."
foreach ($check in (Get-ConsumerList).Heavy) { Write-Output "$($check.State.ToUpperInvariant()): $($check.Id) (consumers-built suite)" }
