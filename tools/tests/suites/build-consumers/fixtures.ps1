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
    $newer = '2026-01-01_00-00-00_02-z'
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
        'no start offset' = { $bad.startedAt = '2026-01-01T00:00:00' }
        'no finish offset' = { $bad.finishedAt = '2026-01-01T00:00:01' }
        'reversed timing' = { $bad.finishedAt = '2025-12-31T23:59:59Z' }
        'future finish' = { $bad.finishedAt = '2999-01-01T00:00:01Z' }
        'wrapped check' = { $bad.checks[0] = @($bad.checks[0]) }
        'wrapped command' = { $bad.command[1] = @($bad.command[1]) }
        'wrapped input' = { $bad.inputPaths[0] = @($bad.inputPaths[0]) }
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
        'no start offset' = 'consumers: newest consumers-built receipt missing or unreadable'
        'no finish offset' = 'consumers: newest consumers-built receipt missing or unreadable'
        'reversed timing' = $wrongIdentity
        'future finish' = $wrongIdentity
        'wrapped check' = $wrongResults
        'wrapped command' = $wrongIdentity
        'wrapped input' = 'consumers: consumers-built input coverage differs from the launcher'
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
    Set-Content -LiteralPath "$Copy/$newResult" -Value ('[' + $valid + ']')
    Assert-Resolution 'wrapped receipt' $subject 'consumers: newest consumers-built receipt missing or unreadable'
    [void][IO.Directory]::CreateDirectory("$Copy/.data/logs/$subject/2025-12-31_23-59-59-other")
    Set-Content -LiteralPath "$Copy/$newResult" -Value $valid
    Assert-Resolution 'newer pass' $newResult
    [void][IO.Directory]::CreateDirectory("$Copy/.data/logs/$subject/2026-01-01_00-00-00_02-b")
    Assert-Resolution 'same time and sequence, other label' $subject 'consumers: ambiguous newest consumers-built attempt'
}

# Exercise the same newest-attempt and input rules used before consuming a guest export.
function Test-ConsumerGuestResolution([string] $Copy) {
    $inventory = Get-Inventory
    $product = @{ Language = 'rust'; Profile = 'direct' }
    $package = $inventory.Packages | Where-Object Id -ceq 'movement-rust'
    $subject = $package.Path
    [void][IO.Directory]::CreateDirectory("$Copy/engine/wasmtime")
    $paths = @(Get-AddonInputs $package $product.Profile)
    $older = '2026-01-01_00-00-00_99-a'
    $newer = '2026-01-01_00-00-00_100-a'
    $receipt = @{
        run = $newer; subject = $subject; result = 'pass'; exitCode = 0
        command = @('tools/wreckshop.ps1', 'check-addon', 'movement-rust')
        startedAt = '2026-01-01T01:00:00+01:00'; finishedAt = '2026-01-01T00:00:01Z'
        addon = $package.Id; language = $product.Language; profile = $product.Profile
        inputPaths = $paths; inputs = Get-InputHashes $Copy $paths
        recordSha256 = Get-RecordHash $inventory $package.Id
        moduleSha256 = 'A' * 64; artifactSha256 = 'A' * 64
    }
    $directory = "$Copy/.data/validation/$subject"
    [void][IO.Directory]::CreateDirectory("$directory/$older")
    $prior = $receipt.Clone()
    $prior.run = $older
    $prior | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath "$directory/$older/result.json"
    [void][IO.Directory]::CreateDirectory("$Copy/.data/logs/$subject/$newer")
    function Assert-GuestResolution([string] $Refusal) {
        $finding = ''
        try { $selected = Get-ConsumerGuestReceipt $Copy $inventory $product }
        catch { $finding = $_.Exception.Message }
        if ($finding -cne $Refusal -or (!$Refusal -and $selected.run -cne $newer)) {
            throw "guest receipt expected '$Refusal' or the current run, observed '$finding' for '$($selected.run)'"
        }
    }
    Assert-GuestResolution 'consumers: newest movement-rust receipt missing or unreadable'
    [void][IO.Directory]::CreateDirectory("$directory/$newer")
    $file = "$directory/$newer/result.json"
    $mutations = @(
        @{ Change = { $bad.run = $older }; Error = 'mismatched movement-rust run, source or target' }
        @{ Change = { $bad.command = @('tools/wreckshop.ps1','layout') }; Error = 'movement-rust receipt identity or input coverage differs' }
        @{ Change = { $bad.command = @('tools/wreckshop.ps1','check-addon','movement-c') }; Error = 'movement-rust receipt identity or input coverage differs' }
        @{ Change = { $bad.command = @('tools/wreckshop.ps1','check','-Language','c,zig','-Offline') }; Error = 'movement-rust receipt identity or input coverage differs' }
        @{ Change = { $bad.exitCode = @(0) }; Error = 'the latest movement-rust build did not pass' }
        @{ Change = { $bad.exitCode = 1 }; Error = 'the latest movement-rust build did not pass' }
        @{ Change = { $bad.result = @('pass') }; Error = 'the latest movement-rust build did not pass' }
        @{ Change = { $bad.inputPaths = @('Cargo.lock') }; Error = 'movement-rust receipt identity or input coverage differs' }
        @{ Change = { $bad.recordSha256 = @($bad.recordSha256) }; Error = 'movement-rust receipt has invalid digests' }
    )
    foreach ($case in $mutations) {
        $bad = $receipt.Clone()
        & $case.Change
        $bad | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $file
        Assert-GuestResolution "consumers: $($case.Error)"
    }
    $receipt | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $file
    Assert-GuestResolution ''
    $receipt.command = @('tools/wreckshop.ps1','check','-Language','c, Rust','-Offline','-RunLabel','a')
    $receipt | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $file
    Assert-GuestResolution ''
    # This log-only attempt sorts below both completed runs. Its label has its own counter.
    [void][IO.Directory]::CreateDirectory("$Copy/.data/logs/$subject/2026-01-01_00-00-00_02-b")
    Assert-GuestResolution 'consumers: ambiguous newest movement-rust attempt'
}

$register = 'markdowns/plan/coverage/fixtures.md'
$source = 'egp-project/demos/egp_demo/egp_demo.tscn'
$firstRow = '| E474 | `egp-project/demos/egp_demo/egp_demo.tscn` |'
function Get-RegisterLine([string] $Copy) {
    (Get-Content -LiteralPath "$Copy/$register" | Where-Object { $_.StartsWith($firstRow) })
}
