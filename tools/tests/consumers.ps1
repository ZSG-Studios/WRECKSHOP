#Requires -Version 7.2
# R0: checks the checkout, then breaks disposable copies and requires the exact findings.
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/consumers.ps1"

$problems = @(Compare-Consumers $root (Get-ConsumerList) (Get-Inventory))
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

function Assert-Findings([object[]] $Actual, [string[]] $Expected) {
    $got = @($Actual | Where-Object { $_ } | Sort-Object -Unique) -join "`n"
    $want = @($Expected | Sort-Object -Unique) -join "`n"
    if ($got -cne $want) { throw "expected:`n$want`nfound:`n$got" }
}

function Get-Findings([string] $Copy, [hashtable] $List) { Compare-Consumers $Copy $List (Get-Inventory) }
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
    return [byte[]](@(0, 97, 115, 109, 1, 0, 0, 0, 7, $section.Count) + $section.ToArray())
}

$register = 'markdowns/plan/coverage/fixtures.md'
$firstRow = '| E474 | `egp-project/demos/egp_demo/egp_demo.tscn` |'
function Get-RegisterLine([string] $Copy) {
    (Get-Content -LiteralPath "$Copy/$register" | Where-Object { $_.StartsWith($firstRow) })
}

$cases = [ordered]@{
    'positive-control' = { param($copy, $list)
        Assert-Findings (Get-Findings $copy $list) @() }
    'register-row-removed' = { param($copy, $list)
        Edit-File "$copy/$register" (Get-RegisterLine $copy) ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: register Scene has 47 rows, expected 48' }
    'register-row-duplicated' = { param($copy, $list)
        $line = Get-RegisterLine $copy
        Edit-File "$copy/$register" $line "$line`n$line"
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: register repeats egp-project/demos/egp_demo/egp_demo.tscn'
            'consumers: register Scene has 49 rows, expected 48') }
    'register-disposition-empty' = { param($copy, $list)
        Edit-File "$copy/$register" 'Recreate the interaction and instanced drone blend as a public package with WESL. No host gameplay script.' ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: register has no disposition for egp-project/demos/egp_demo/egp_demo.tscn' }
    'register-anchor-broken' = { param($copy, $list)
        $line = Get-RegisterLine $copy
        Edit-File "$copy/$register" $line $line.Replace('#graphics', '#graphic')
        Assert-Findings (Get-Findings $copy $list) 'consumers: register links to a missing heading for egp-project/demos/egp_demo/egp_demo.tscn' }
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
        Set-Content -LiteralPath "$copy/sdk/runtimes/quickjs/more.c" -Value '// more'
        Assert-Findings (Get-Findings $copy $list) 'consumers: no adapter decision for sdk/runtimes/quickjs/more.c' }
    'adapter-decision-empty' = { param($copy, $list)
        (Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp').Decision = ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: no decision for sdk/runtimes/luau/adapter.cpp' }
    'adapter-api-empty' = { param($copy, $list)
        (Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp').Api = ''
        Assert-Findings (Get-Findings $copy $list) 'consumers: shim names no API: sdk/runtimes/luau/adapter.cpp' }
    'adapter-removed-early' = { param($copy, $list)
        Remove-Item -LiteralPath "$copy/tools/addons/dotnet/pack.mjs"
        Assert-Findings (Get-Findings $copy $list) 'consumers: adapter removed before its rewrite was recorded: tools/addons/dotnet/pack.mjs' }
    'adapter-old-kept' = { param($copy, $list)
        $row = Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs'
        $row.State = 'done'
        $row.Replacement = 'tools/addons/dotnet/bindings.proj'
        Assert-Findings (Get-Findings $copy $list) 'consumers: old adapter still beside its replacement: tools/addons/dotnet/pack.mjs' }
    'scenario-unmapped' = { param($copy, $list)
        $list.Scenarios = @($list.Scenarios | Where-Object Name -cne 'rejoin')
        Assert-Findings (Get-Findings $copy $list) 'consumers: scenario rejoin is not mapped' }
    'export-added' = { param($copy, $list)
        Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value 'int egp_extra(void);'
        Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted export egp_extra' }
    'export-renamed' = { param($copy, $list)
        foreach ($file in $sources) {
            if ($file -cmatch '^(markdowns|documents|tools/tests)/|\.md$') { continue }
            $text = [string](Get-Content -LiteralPath "$copy/$file" -Raw)
            if ($text.Contains('egp_managed_ticks')) {
                Set-Content -LiteralPath "$copy/$file" -Value $text.Replace('egp_managed_ticks', 'egp_managed_tocks') -NoNewline
            }
        }
        Assert-Findings (Get-Findings $copy $list) @(
            'consumers: unlisted export egp_managed_tocks'
            'consumers: listed export not in source: egp_managed_ticks') }
    'built-export-extra' = { param($copy, $list)
        Assert-Findings (Compare-BuiltExports 'ok' (New-Module 'memory', 'egp_buffer', 'egp_exchange') 'direct' $list) @()
        Assert-Findings (Compare-BuiltExports 'bad' (New-Module 'egp_buffer', 'egp_exchange', 'egp_load') 'direct' $list) `
            'consumers: bad exports egp_buffer, egp_exchange, egp_load' }
    'built-bytes-differ' = { param($copy, $list)
        [IO.File]::WriteAllBytes("$copy/old.bin", [byte[]](1, 2, 3))
        [IO.File]::WriteAllBytes("$copy/new.bin", [byte[]](1, 2, 3))
        Assert-Findings (Compare-Artifact "$copy/old.bin" "$copy/new.bin") @()
        [IO.File]::WriteAllBytes("$copy/new.bin", [byte[]](1, 2, 4))
        Assert-Findings (Compare-Artifact "$copy/old.bin" "$copy/new.bin") 'consumers: new.bin differs from its reference' }
}

$executed = @()
$failed = @()
try {
    foreach ($name in $cases.Keys) {
        try {
            & $cases[$name] (New-Copy $name) (Get-ConsumerList)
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
foreach ($check in (Get-ConsumerList).Heavy) { Write-Output "$($check.State.ToUpperInvariant()): $($check.Id) (needs HEAVY)" }
