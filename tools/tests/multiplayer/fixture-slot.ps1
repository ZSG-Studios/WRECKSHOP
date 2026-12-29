# Used only for the two offline fixture commands in a registered validation slot.
function Get-FixtureInputPin([string]$OwnerRoot, [string]$Task) {
    $common = @(
        'xmake.lua','tools/xmake.ps1','tools/workspace.ps1','tools/runs.ps1',
        'tools/windows/validation-lifecycle.ps1','tools/windows/packages.psd1','tools/windows/rust.psd1',
        'tools/windows/archives.ps1','tools/windows/toolchain.ps1','tools/tests/multiplayer/fixture-slot.ps1',
        'tools/tests/suite-registry.ps1','tools/tests/suite-runner.ps1','tools/tests/suites/gameplay-common.ps1',
        'tools/live/scenarios/rejoin.ps1','tools/live/scenarios/plan.ps1','tools/live/scenarios/input.ps1',
        'tools/live/scenarios/rejoin-variants.psd1','tools/live/session/native-before-expiry.ps1'
    )
    $suite = switch -CaseSensitive ($Task) {
        'test-live-variants' {
            'tools/tests/multiplayer/variants-cases.ps1'
            'tools/live/session/evidence.ps1','tools/live/session/observations.ps1'
            'tools/live/session/replacement.ps1','tools/live/session/variants.ps1'
        }
        'test-live-fixtures' {
            'tools/live/graph.ps1','tools/live/observations.ps1','tools/live/trace.ps1'
            'tools/live/session/evidence.ps1','tools/live/session/observations.ps1','tools/live/session/early-movement.ps1'
            'tools/live/scenarios/lane-limit.ps1','tools/live/session/lane-limit.ps1'
            'tools/live/performance.ps1','tools/live/h11-functional.ps1','tools/live/pins.ps1'
            'tools/live/scenarios/rejoin-receipt.ps1','tools/tests/multiplayer/expected.psd1'
            'tools/live/scenarios/first-playable.psd1','tools/live/scenarios/full-display.ps1'
            'tools/live/scenarios/d29-plan.ps1','tools/live/scenarios/d29-map.psd1'
            'tools/live/session/protocol.ps1','tools/live/session/viewer-display.ps1'
            'tools/live/session/full-viewer-display.ps1','tools/live/session/full-display-binding.ps1'
            'tools/live/session/full-plan.ps1','tools/live/session/full-display-review.ps1'
            'tools/live/session/d29-control-exercise.ps1','tools/wreckshop.ps1'
            'tools/live/scenarios/rejoin-observations.ps1','tools/live/scenarios/rejoin-review.ps1'
            foreach ($name in 'runner-cases','graph-cases','compare-cases','compare','observations',
                'full-display-readiness','full-plan-cases','d29-projection-cases','trace-cases',
                'performance-cases','h11-functional-cases','impairment-cases','impairment','pins-cases','rejoin-cases') {
                "tools/tests/multiplayer/$name.ps1"
            }
        }
        default { throw 'Unknown isolated fixture command.' }
    }
    # Bind only the suites reached by this command, including their shared fixtures.
    $modules = if ($Task -ceq 'test-live-variants') { 'gameplay-variants' } else {
        'launch-fixtures','launch-graph','launch-pins',
        'gameplay-compare','gameplay-observations','gameplay-full-plan','gameplay-d29',
        'gameplay-trace','gameplay-movement','gameplay-impairment','gameplay-rejoin',
        'rendering-display','rendering-performance','rendering-physics'
    }
    foreach ($module in $modules) {
        $folder = Join-Path $OwnerRoot "tools/tests/suites/$module"
        $files = [string[]]@(foreach ($item in Get-ChildItem -LiteralPath $folder -Recurse -File -Force -ErrorAction Stop) {
            [IO.Path]::GetRelativePath($OwnerRoot, $item.FullName).Replace('\','/')
        })
        if ($files -cnotcontains "tools/tests/suites/$module/suite.psd1" -or
            $files -cnotcontains "tools/tests/suites/$module/run.ps1") { throw "Missing fixture suite $module." }
        [Array]::Sort($files, [StringComparer]::Ordinal)
        $suite += $files
    }
    $rows = @([IO.Path]::GetFullPath($OwnerRoot).ToUpperInvariant(),$Task,'--offline')
    foreach ($file in $common + $suite) {
        $rows += "$file $((Get-FileHash -LiteralPath (Join-Path $OwnerRoot $file) -ErrorAction Stop).Hash)"
    }
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($rows -join [char]10))))
}

function Get-FixtureRunParent([string]$Task, [string]$Suite) {
    $slot = $env:WRECKSHOP_VALIDATION_SLOT
    $run = $env:WRECKSHOP_FIXTURE_RUN
    if (!$slot -or $slot.Length -gt 24 -or $slot -cnotmatch '\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z' -or
        $run -cnotmatch '\A\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d(?:_\d{2,})?\z' -or
        $Task -cne $env:WRECKSHOP_FIXTURE_TASK -or $Task -cnotin @('test-live-variants','test-live-fixtures') -or
        ($Task -ceq 'test-live-variants' -and $Suite -cne 'variants') -or
        ($Task -ceq 'test-live-fixtures' -and $Suite -cnotin @(
            'trace','pins','rejoin','full-display-readiness','d29-projection'
        ))) { throw 'Missing or mismatched fixture slot context.' }
    $checkout = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
    $base = Join-Path $checkout ".data/tmp/validation-$slot"
    $parent = Join-Path $base "testing/multiplayer/$Task/$run"
    if ((Get-Location).ProviderPath -ine $checkout -or !$env:XMAKE_GLOBALDIR -or !$env:XMAKE_CONFIGDIR -or
        [IO.Path]::GetFullPath($env:XMAKE_GLOBALDIR) -ine (Join-Path $base 'cache/xmake') -or
        [IO.Path]::GetFullPath($env:XMAKE_CONFIGDIR) -ine (Join-Path $base 'build/xmake') -or
        !(Test-Path -LiteralPath (Join-Path $base "tmp/run-claims/$run") -PathType Leaf) -or
        !(Test-Path -LiteralPath $parent -PathType Container)) { throw 'Fixture workspace differs from its launcher.' }
    foreach ($tempPath in $env:TEMP,$env:TMP,$env:TMPDIR) {
        if (!$tempPath -or [IO.Path]::GetFullPath($tempPath) -ine (Join-Path $base 'tmp')) {
            throw 'Fixture temp differs from its launcher.'
        }
    }
    $parent
}

function Get-FixtureScratch([string]$Task, [string]$Suite) {
    $parent = Get-FixtureRunParent $Task $Suite
    Join-Path $parent "$Suite-$([guid]::NewGuid().ToString('N'))"
}

function Get-ScenarioFixtureRoot([string]$Scratch, [object]$FixtureCase) {
    if ($FixtureCase -isnot [string] -or $FixtureCase -cnotin 'Readiness','FullDisplay','AddonDenial') {
        throw 'Unknown scenario fixture case.'
    }
    $suite = if ($FixtureCase -ceq 'Readiness') { 'full-display-readiness' } else { 'd29-projection' }
    $parent = Get-FixtureRunParent 'test-live-fixtures' $suite
    $relative = [IO.Path]::GetRelativePath($parent, $Scratch).Replace('\','/')
    $tail = if ($FixtureCase -ceq 'Readiness') { '' } else { "/$FixtureCase" }
    if ($relative -cnotmatch ("\A$suite-" + '[a-f0-9]{32}' + $tail + '\z')) {
        throw 'Scenario scratch differs from the selected fixture run or case.'
    }
    $parent
}

function Get-FixturePlannerRoot([string]$Scratch) {
    $task = $env:WRECKSHOP_FIXTURE_TASK
    $suite = if ($task -ceq 'test-live-variants') { 'variants' } else { 'rejoin' }
    $parent = Get-FixtureRunParent $task $suite
    $relative = [IO.Path]::GetRelativePath($parent, $Scratch).Replace('\','/')
    $pattern = if ($suite -ceq 'variants') { '\Avariants-[a-f0-9]{32}/[a-z][a-z0-9-]*\z' }
               else { '\Arejoin-[a-f0-9]{32}\z' }
    if ($relative -cnotmatch $pattern) { throw 'Rejoin scratch differs from the selected fixture run.' }
    $parent
}

# Called under Invoke-SlotConsumer's exclusive lock. Keep the existing bootstrap and project probe.
function Invoke-FixtureSlot([string]$Task, [scriptblock]$Launch) {
    $ledger = Get-SlotLifecycleRoot $root
    $ticket = Read-SlotRecord (Join-Path $ledger "$validationSlot.ticket.json")
    $scope = Get-ApprovedSlotScope $ledger $ticket
    $expected = $scope.fixtureInputs.$Task
    if ($expected -isnot [string] -or $expected -cnotmatch '\A[A-F0-9]{64}\z' -or
        $expected -cne (Get-FixtureInputPin $root $Task)) { throw 'Missing or stale approved fixture inputs.' }
    $subject = "multiplayer/$Task"
    $runId = New-RunId ([datetime]::UtcNow) $subject
    $output = Get-RunPaths $subject
    foreach ($path in $output.Values) {
        Assert-ValidationDirectory $path -AllowMissing
        [void](New-Item -ItemType Directory -Path $path -ErrorAction Stop)
        Assert-ValidationDirectory $path
    }
    $result = [ordered]@{
        job=$ticket.job; slot=$validationSlot; scope=$ticket.scopeSha; task=$Task; run=$runId
        before=$expected; after=$null; started=[datetime]::UtcNow.ToString('o'); outcome='failed'
    }
    try {
        Invoke-InWorkspace -ToolBootstrap {
            $previousTask = $env:WRECKSHOP_FIXTURE_TASK
            $previousRun = $env:WRECKSHOP_FIXTURE_RUN
            $env:WRECKSHOP_FIXTURE_TASK = $Task
            $env:WRECKSHOP_FIXTURE_RUN = $runId
            try { & $Launch }
            finally {
                [Environment]::SetEnvironmentVariable('WRECKSHOP_FIXTURE_TASK', ($previousTask ?? [NullString]::Value), 'Process')
                [Environment]::SetEnvironmentVariable('WRECKSHOP_FIXTURE_RUN', ($previousRun ?? [NullString]::Value), 'Process')
            }
        } *>&1 | Tee-Object -LiteralPath (Join-Path $output.logs 'dispatch.log')
        $result.after = Get-FixtureInputPin $root $Task
        if ($result.after -cne $expected) { throw 'Fixture inputs changed during dispatch.' }
        $result.outcome = 'dispatch-completed'
    } finally {
        $result.ended = [datetime]::UtcNow.ToString('o')
        Write-SlotRecord (Join-Path $output.validation 'dispatch.json') $result
    }
}
