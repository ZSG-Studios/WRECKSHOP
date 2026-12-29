#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

. "$PSScriptRoot/../fixture-inventory.ps1"

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    $suites = "$copy/tools/tests/suites"
    # These legacy commands now delegate their case inventories to suite manifests.
    foreach ($entry in @(
        @{ Name = 'launch-graph'; Id = 'live-role-graph-fixture'; Case = 'protocol-missing'; Wrong = 'protocol-unexpected' }
        @{ Name = 'launch-trial-routing'; Id = 'live-trial-routing-fixture'; Case = 'zero-route'; Wrong = 'wrong-route' }
    )) {
        $expected = ($inventory.Suites | Where-Object Id -ceq $entry.Id).Cases
        $directory = "$suites/$($entry.Name)"
        Assert-Findings (Compare-Cases $expected (Read-RegisteredSuite $directory).Cases.Id) @()
        Edit-File "$directory/suite.psd1" "Id = '$($entry.Case)'" "Id = '$($entry.Wrong)'"
        Assert-Findings (Compare-Cases $expected (Read-RegisteredSuite $directory).Cases.Id) @(
            "results: missing case $($entry.Case)"
            "results: unexpected case $($entry.Wrong)")
    }

    # The frozen PF1 names predate the kebab-case names in the rendering suite.
    $performanceIds = [ordered]@{
        baseline = 'baseline'; noFooter = 'missing-footer'; writerGap = 'reported-writer-gap'
        hiddenGap = 'hidden-sequence-gap'; wrongProcess = 'wrong-process'; duplicateFrame = 'duplicate-frame'
        withheldPresentation = 'missing-presentation'; insufficientInput = 'insufficient-input'
        latencyMiss = 'latency-miss'; wrongExtent = 'wrong-extent'; debt = 'boundary-debt'
        slowAuthority = 'slow-authority'; headroomMiss = 'headroom-miss'; oneSecond = 'one-second-stall'
        exactly99 = 'exactly-99-percent'; below99 = 'below-99-percent'
        unreviewed = 'unreviewed-gates'; shortWindow = 'short-window'
    }
    $performance = ($inventory.Suites | Where-Object Id -ceq 'live-performance-fixture').Cases
    Assert-Findings (Compare-Cases $performance @($performanceIds.Keys)) @()
    $registered = Read-RegisteredSuite "$suites/rendering-performance"
    Assert-Findings (Compare-Cases @($performanceIds.Values) $registered.Cases.Id) @()

    $fixtureSources = @(
        @{ Id = 'live-observation-fixture'; File = 'compare-cases.ps1'; Pattern = "(?m)^(?:'PASS |    @\{ Id=')([^']+)'" }
        @{ Id = 'live-normalizer-positive'; File = 'observations.ps1'; Pattern = "(?m)(?:^    Positive = @\(|\G,[ \t]*)'([^']+)'" }
        @{ Id = 'live-normalizer-negative'; File = 'observations.ps1'; Pattern = "(?m)^    @\{ Name='([^']+)'" }
        @{ Id = 'live-impairment-fixture'; File = 'impairment-cases.ps1'; Pattern = "(?m)^(?:'PASS |    @\{ Id = ')([^']+)'" }
        @{ Id = 'live-trace-positive'; File = 'trace-cases.ps1'; Pattern = "(?m)(?:Positive\s*=\s*@\(|\G,[ \t]*)'([^']+)'" }
        @{ Id = 'live-trace-negative'; File = 'trace-cases.ps1'; Pattern = "(?m)^    @\{id='([^']+)'" }
        @{ Id = 'live-rejoin-fixture'; File = 'rejoin-cases.ps1'; Pattern = '(?m)(?:^foreach \(\$proof in |\G,)''([^'']+)''' }
        @{ Id = 'live-offline-fixtures'; File = 'runner-cases.ps1'; Pattern = '(?m)^    (\w+) = @\{' }
    )
    foreach ($source in $fixtureSources) {
        $expected = ($inventory.Suites | Where-Object Id -ceq $source.Id).Cases
        $actual = @(Read-Stage1FixtureCases $copy $source.File $source.Pattern)
        $problems = @(Compare-Cases $expected $actual)
        if ($problems) { throw "$($source.Id): $($problems -join ', ')" }
    }
    $replacement = $inventory.Suites | Where-Object Id -ceq 'live-replacement-fixture'
    $replacementPass = "(?m)(?:^\s*Positive\s*=\s*@\(|\G,[ \t]*)'([^']+)'"
    $replacementRefused = "(?m)^    @\{id='([^']+)'"
    Assert-Findings (Compare-Cases $replacement.Pass @(Read-Stage1FixtureCases $copy 'replacement-cases.ps1' $replacementPass)) @()
    Assert-Findings (Compare-Cases $replacement.Refused @(Read-Stage1FixtureCases $copy 'replacement-cases.ps1' $replacementRefused)) @()

    $variants = $inventory.Suites | Where-Object Id -ceq 'live-variants-fixture'
    $variantSource = Get-Content -LiteralPath "$copy/tools/tests/multiplayer/variants-cases.ps1" -Raw
    $variantCases = [regex]::Matches($variantSource, "(?m)^    '([^']+)'\s*=\s*@\{Proof=[^\r\n]+")
    $expectedRefusals = @($variantCases | Where-Object Value -cmatch '\bError\s*=')
    $expectedPasses = @($variantCases | Where-Object Value -cnotmatch '\bError\s*=')
    Assert-Findings (Compare-Cases $variants.Pass @($expectedPasses | ForEach-Object { $_.Groups[1].Value })) @()
    Assert-Findings (Compare-Cases $variants.Refused @($expectedRefusals | ForEach-Object { $_.Groups[1].Value })) @()

    $runner = Get-Content -LiteralPath "$copy/tools/tests/multiplayer/runner-cases.ps1" -Raw
    $runnerRows = [regex]::Matches($runner, "(?m)^    (\w+) = @\{\s*File = '([^']+)'")
    $families = ($inventory.Suites | Where-Object Id -ceq 'live-offline-fixtures').Cases
    Assert-Findings (Compare-Cases $families @($runnerRows | ForEach-Object { $_.Groups[1].Value })) @()
    foreach ($entry in $runnerRows) {
        $suite = $entry.Groups[1].Value
        $file = $entry.Groups[2].Value
        $expectedFile = $suite -ceq 'observations' ? 'observations.ps1' : "$suite-cases.ps1"
        if ($file -cne $expectedFile) { throw "Offline fixture target $suite expected $expectedFile, found $file." }
    }
    $pinFixture = $inventory.Suites | Where-Object Id -ceq 'live-pin-fixture'
    $pinRefusals = "(?m)^[ \t]*Assert-PinFailure '([^']+)'"
    $pinVectors = "(?m)^    '([^']+)' = '[0-9A-F]{64}'"
    $pinCases = (Read-RegisteredSuite "$suites/launch-pins").Cases
    $pinSource = @($pinCases | ForEach-Object { Get-Content -LiteralPath $_.File -Raw }) -join [char]10
    Assert-Findings (Compare-Cases $pinFixture.RefusalFragments @(
        [regex]::Matches($pinSource, $pinRefusals) | ForEach-Object { $_.Groups[1].Value })) @()
    Assert-Findings (Compare-Cases $pinFixture.MovementVectors @(
        [regex]::Matches($pinSource, $pinVectors) | ForEach-Object { $_.Groups[1].Value })) @()
    $rejoin = $inventory.Suites | Where-Object Id -ceq 'live-rejoin-fixture'
    $rejoinSource = Get-Content -LiteralPath "$copy/tools/tests/multiplayer/rejoin-cases.ps1" -Raw
    Confirm-RejoinFixtureDeclarations $rejoinSource $rejoin

    $manifests = Get-Stage1ManifestInventory $inventory
    foreach ($name in $manifests.Keys) {
        $problems = @(Compare-Stage1Manifest "$suites/$name" $manifests[$name])
        if ($problems) { throw "$name/suite.psd1: $($problems -join ', ')" }
    }

    # Remove registrations only in this control's disposable copy. The wrapper
    # declarations and the case files remain present, so neither can mask the gap.
    $omissions = @{
        'gameplay-variants' = 'observer-reversed-crash-start'
        'gameplay-rejoin' = 'missing-replacement-motion'
        'launch-fixtures' = 'observations-and-projection-rows'
    }
    foreach ($name in $omissions.Keys) {
        $id = $omissions[$name]
        $file = "$suites/$name/suite.psd1"
        $rows = Get-Content -LiteralPath $file
        Set-Content -LiteralPath $file -Value ($rows -cnotmatch "^\s*@\{\s*Id\s*=\s*'$id'")
        Assert-Findings (Compare-Stage1Manifest "$suites/$name" $manifests[$name]) "results: missing case $id"
    }
}
