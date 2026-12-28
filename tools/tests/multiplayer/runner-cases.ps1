#Requires -Version 7.2
# Runs only the reviewed data fixtures. Results belong to separate suites.
$ErrorActionPreference = 'Stop'

$fixtures = [ordered]@{
    graph = @{
        File = 'graph-cases.ps1'
        Rows = 'graphs-and-type-only-origins proc-macro-rows-and-origins proc-macro-malformed-row proc-macro-vendored-origin-refused empty-graph truncated-depth forbidden-closure client-control-missing registry-bevy-refused opposite-role-refused missing-protocol-feature protocol-match protocol-mismatch protocol-missing' -split ' '
    }
    compare = @{
        File = 'compare-cases.ps1'
        Rows = 'positive missing duplicate wrong-tick cross-session wrong-body wrong-epoch reused-clean-process aliased-clean-process reused-process hidden-position-leak hidden-contact-cue wrong-owner partial-effect rejoin-cue repeat-contact bad-number loss missing-loss-accounting wrong-platform' -split ' '
    }
    observations = @{
        File = 'observations.ps1'
        Positive = 'matched-process-attempts preserve-recipient-disagreement' -split ' '
        Negative = 'missing-recipient duplicate-recipient wrong-tick missing-cues dropped different-run wrong-worker-tick missing-worker wrong-crash-process wrong-clean-process wrong-clean-epoch reused-clean-process missing-clean-trace different-host-row-session' -split ' '
    }
    trace = @{
        File = 'trace-cases.ps1'
        Positive = 'disconnect-and-sparse-worker-restart independent-disagreement-preserved baseline-replay-remains-visible bounded-interruption-prefix-and-fresh-commit launcher-and-sidecar-without-legacy-receipt native-validator-copies-and-unchanged-state' -split ' '
        Negative = 'incomplete-collection wrong-client-attempt missing-worker-footer wrong-worker-pid wrong-worker-tick missing-launcher-interruption-receipt wrong-interrupted-child-exit uncommitted-prefix unproven-prefix-gap missing-fresh-commit missing-complete-host-stop missing-view-observation missing-peer-expiry missing-qualification-row refused-already-exited qualification-wrong-requested-incarnation qualification-unrelated-tick qualification-wrong-exit unrelated-qualification-in-normal-run launcher-recovery-cites-unrelated-row native-validator-arming-only native-control-receipt-scope native-control-receipt-host native-validator-unproven-result native-validator-unrelated-request native-validator-duplicate native-validator-authority-change native-validator-recipient-change' -split ' '
    }
    performance = @{ File = 'performance-cases.ps1'; Summary = '^Performance fixture: 18/18 cases passed\.$' }
    impairment = @{
        File = 'impairment-cases.ps1'
        Rows = 'identity delay loss jitter duplicate reorder combined all-lost repeat-and-loss-ledger consumer-delivery empty duplicate-input-id invalid-input-id invalid-seed invalid-threshold negative-delay' -split ' '
    }
    pins = @{ File = 'pins-cases.ps1'; Summary = '^Live pin fixture cases passed: .+$' }
    rejoin = @{ File = 'rejoin-cases.ps1'; Summary = '^Passed two rejoin plans and 14 disproof fixtures\. Inputs: .+$' }
}

function Confirm-FixtureRows([string] $Suite, [string[]] $Expected, [string[]] $Actual) {
    if (($Expected -join "`n") -cne ($Actual -join "`n")) {
        throw "$Suite reported a different case inventory. Expected [$($Expected -join ', ')], observed [$($Actual -join ', ')]."
    }
}

$failed = [Collections.Generic.List[string]]::new()
$root = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
Push-Location -LiteralPath $root
try {
    foreach ($entry in $fixtures.GetEnumerator()) {
        $suite = $entry.Key
        $fixture = $entry.Value
        $file = Join-Path $PSScriptRoot $fixture.File
        $observed = [Collections.Generic.List[object]]::new()
        try {
            if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing fixture $($fixture.File)." }
            $priorExit = $global:LASTEXITCODE
            try {
                $global:LASTEXITCODE = 0
                & $file 2>&1 | ForEach-Object { $observed.Add($_) }
                $fixtureExit = $global:LASTEXITCODE
            } finally {
                $global:LASTEXITCODE = $priorExit
            }
            $fixtureErrors = @($observed | Where-Object { $_ -is [Management.Automation.ErrorRecord] })
            if ($fixtureErrors.Count -or $fixtureExit -ne 0) {
                throw "Fixture emitted $($fixtureErrors.Count) errors and exit code $fixtureExit."
            }
            if ($fixture.Rows) {
                Confirm-FixtureRows $suite @($fixture.Rows | ForEach-Object { "PASS $_" }) ($observed.ToArray())
                foreach ($case in $fixture.Rows) { "PASS $suite/$case" }
            } elseif ($fixture.Positive) {
                if ($observed.Count -ne 1 -or $observed[0].Result -cne 'pass') {
                    throw "$suite did not publish one passing structured result."
                }
                Confirm-FixtureRows "$suite positive" $fixture.Positive $observed[0].Positive
                Confirm-FixtureRows "$suite negative" $fixture.Negative $observed[0].Negative
                foreach ($case in ($fixture.Positive + $fixture.Negative)) { "PASS $suite/$case" }
            } else {
                if ($observed.Count -ne 1 -or $observed[0] -isnot [string] -or $observed[0] -cnotmatch $fixture.Summary) {
                    throw "$suite did not publish its expected completion summary."
                }
                "PASS $suite suite: $($observed[0])"
            }
        } catch {
            $failed.Add($suite)
            foreach ($row in $observed) {
                if ($row -is [Management.Automation.ErrorRecord]) {
                    Write-Error -ErrorAction Continue -ErrorRecord $row
                } else {
                    "OBSERVED $suite $row"
                }
            }
            "FAIL ${suite}: $($_.Exception.Message)"
            Write-Error -ErrorAction Continue -ErrorRecord $_
        }
    }
} finally {
    Pop-Location
}
if ($failed.Count) { throw "Offline multiplayer fixture suites failed: $($failed -join ', ')." }
"Offline multiplayer fixture suites: $($fixtures.Count)/$($fixtures.Count) passed."
