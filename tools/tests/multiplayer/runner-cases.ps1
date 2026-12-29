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
        # EN71 Full display rows, followed by the D29 projection contract.
        FollowupRows = @(
            'PASS existing complete evidence'
            'PASS delayed original publication completed across two writes'
            'PASS delayed timed admission and original B publication'
            'PASS publication contradicts missing timed admission'
            'PASS never ready by existing watchdog'
            'PASS ready only at first wake'
            'PASS expired during complete read'
            'PASS malformed complete row'
            'PASS contradictory complete B publication'
            'PASS duplicate complete B publication'
            'PASS matching and contradictory B publications'
            'PASS replaced original record'
            'PASS selected route cannot use Full binding'
            'PASS: typed synthetic Full reader with exact 25/44 and all three wakes.'
            'PASS: changed frozen annotation under original pin'
            'PASS: missing anchor'
            'PASS: wrong anchor'
            'PASS: missing script'
            'PASS: wrong script path'
            'PASS: wrong planner preimage'
            'PASS: changed scenario bytes'
            'PASS: wrong reviewed annotation digest'
            'PASS: displaced annotated checkpoint with matching raw digest'
            'PASS: wrong independently supplied review digest'
            'PASS: wrong independently supplied receipt digest'
            'PASS PK39 -> installed Full intake -> EV61; review=<SHA256> plan=<SHA256>; 46 ordered steps; 25/44; A:1,B:1,B:2'
            'PASS: wrong closed anchorTick'
            'PASS: wrong closed anchorSourceTick'
            'PASS: wrong closed anchorLeadTicks'
            'PASS: missing explicit review'
            'PASS: missing fifth field'
            'PASS: extra PlanBytes field'
            'PASS: closed annotation byte swap'
            'PASS: repinned annotated wake swap'
            'PASS: EarlyMovement explicit Full review'
            'PASS: Protocol explicit Full review'
            'PASS: independent Full Plan and Application reach the existing native settings validator.'
            'PASS: previous flat plan only'
            'PASS: absent independent Application'
            'PASS: unreviewed Application substitution'
            'PASS: exchanged native verdict despite fresh envelope pin'
            'PASS original Full settings and actual verdict before original schedule'
            'PASS: settings row outside Full'
            'PASS: missing independent settings'
            'PASS: missing native settings'
            'PASS: duplicate native settings'
            'PASS: refused native settings'
            'PASS: refused acquired verdict'
            'PASS: foreign source digest'
            'PASS: foreign scenario digest'
            'PASS: foreign original Host'
            'PASS: foreign captured Host'
            'PASS: native settings for A'
            'PASS: native settings for another B epoch'
            'PASS: native settings for another B peer'
            'PASS: changed original B admission'
            'PASS: changed original anchor source'
            'PASS: changed native anchor'
            'PASS: changed native wake'
            'PASS: changed native fence'
            'PASS: string native fence'
            'PASS: forged acquired tick'
            'PASS: approval after first wake'
            'PASS: approval before B baseline'
            'PASS: schedule before approval'
            'PASS: changed original lead'
            'PASS: changed separately reviewed request'
            'PASS: Full result is not read while Host active'
            'PASS Full submission before wake and authentic result after closure'
            'PASS: closed application cannot be read twice'
            'PASS: explicit startup in non-Full mode'
            'PASS: startup selection differs from reviewed scenario'
            'PASS: request cannot use replacement B'
            'PASS: request cannot be submitted at first wake'
            'PASS: submission return at wake refuses'
            'PASS: submitted request cannot be retried'
            'PASS: missing late result'
            'PASS: incomplete authority footer'
            'PASS: native refusal at closure'
            'PASS: native application at wake'
            'PASS: early native application'
            'PASS: native row missing from closed journal'
            'PASS: late result for another Host'
            'PASS d29-FullDisplay-exact-projection'
            'PASS d29-FullDisplay-case-binding'
            'PASS d29-AddonDenial-exact-projection'
            'PASS d29-AddonDenial-case-binding'
            'PASS d29-stock-and-map-are-distinct'
        )
    }
    trace = @{
        File = 'trace-cases.ps1'
        Positive = 'disconnect-and-sparse-worker-restart independent-disagreement-preserved baseline-replay-remains-visible bounded-interruption-prefix-and-fresh-commit launcher-and-sidecar-without-legacy-receipt native-validator-copies-and-unchanged-state full-native-timeout-retirement' -split ' '
        Negative = 'incomplete-collection wrong-client-attempt missing-worker-footer wrong-worker-pid wrong-worker-tick missing-launcher-interruption-receipt wrong-interrupted-child-exit uncommitted-prefix unproven-prefix-gap missing-fresh-commit missing-complete-host-stop missing-view-observation missing-peer-expiry missing-qualification-row refused-already-exited qualification-wrong-requested-incarnation qualification-unrelated-tick qualification-wrong-exit unrelated-qualification-in-normal-run launcher-recovery-cites-unrelated-row native-validator-arming-only native-control-receipt-scope native-control-receipt-host native-validator-unproven-result native-validator-unrelated-request native-validator-duplicate native-validator-authority-change native-validator-recipient-change full-timeout-canonical-kind-mislabeled full-timeout-canonical-omitted full-timeout-canonical-sample-duplicated full-timeout-canonical-alias-duplicates-predicate full-timeout-missing-native-retirement full-timeout-missing-receipt full-timeout-at-exclusive-cutoff full-timeout-unknown-kind full-timeout-unknown-cause full-timeout-missing-idle full-timeout-short-idle full-timeout-duplicate-retirement full-timeout-retired-before-admission full-timeout-replacement-before-retirement full-timeout-receipt-disagrees full-timeout-reversed-b-admissions full-timeout-a-admitted-after-b full-timeout-late-prior-retirement full-timeout-wrong-first-admission-ordinal full-timeout-wrong-launched-a-ordinal full-timeout-phase-disagrees' -split ' '
    }
    performance = @{
        File = 'performance-cases.ps1'
        Summary = '\APerformance fixture: 18/18 cases passed\.\z'
        # EN71 H11 positives and refusals, in producer order.
        FollowupRows = @(
            'PASS composed original role wire rows, tick identity, carry and recovery'
            'PASS missing injection occurrence'
            'PASS foreign client frame'
            'PASS independent timeline mismatch'
            'PASS false tick recorder debt'
            'PASS exact intentional solo pause retains fractional carry'
            'PASS changed solo carry'
            'PASS exact writer gap invalidates affected sequence window'
            'PASS pressure with absent gap'
            'PASS intermediate tick misreported'
            'PASS adjacent timeline offset'
            'PASS adjacent overstep discontinuity'
            'PASS fixed phase reordered'
            'PASS missing per-tick 3D solve'
            'PASS unexpected pause during recovery'
            'PASS foreign capture with same frame and tick'
            'PASS equal but false solo endpoint debt'
            'PASS responsive client frame during original Host stall'
            'PASS delayed original confirmation with exact extraction association'
            'PASS dropped render association'
            'PASS cached substep without actual translation'
            'PASS substituted original before-probe'
            'PASS distinct Sink wait and driver durations preserve residual and new arrival'
            'PASS removed native hold with unchanged ticks'
            'PASS shifted hold to next update'
            'PASS duplicate hold across original updates'
            'PASS borrowed hold from foreign original recorder'
            'PASS borrowed stamp before original update start'
            'PASS short native elapsed wait despite full sampled second'
            'PASS resume after original update end'
            'PASS next update omits native hold residual despite recovery'
            'PASS wrapped native hold anchor'
            'PASS lossless byte-backed original window through first zero debt'
            'PASS substitute byte stream against original pin'
            'PASS duplicate native hold after first zero debt'
            'PASS resume after original fixed processing'
            'PASS inside'
            'PASS earlier confirmation'
            'PASS later extraction'
            'PASS foreign client source'
            'PASS foreign QPC domain'
            'PASS missing owner binding'
            'PASS absent frame stamp'
            'PASS frame after resume'
            'PASS different extraction key'
            'PASS different selected frame sequence'
            'PASS different selected confirmation sequence'
            'PASS array-wrapped confirmation tick'
            'PASS duplicate QPC bracket outside recovery'
            'PASS wrong current process'
            'PASS AD36 stationary 2d at interior visit'
            'PASS AD36 stationary 3d at interior visit'
            'PASS AD36 displaced timeline visit'
            'PASS AD36 missing interior tick'
            'PASS AD36 duplicate interior tick'
            'PASS AD36 mismatched extraction epoch'
            'PASS AD36 mismatched PF1 key'
            'PASS AD36 original capture loss'
        )
    }
    impairment = @{
        File = 'impairment-cases.ps1'
        Rows = 'identity delay loss jitter duplicate reorder combined all-lost repeat-and-loss-ledger consumer-delivery empty duplicate-input-id invalid-input-id invalid-seed invalid-threshold negative-delay' -split ' '
    }
    pins = @{ File = 'pins-cases.ps1'; Summary = '^Live pin fixture cases passed: .+$' }
    rejoin = @{
        File = 'rejoin-cases.ps1'
        Summary = '^Passed two rejoin plans and 22 disproof fixtures\. Inputs: .+$'
        ReceiptCases = 'complete-crash complete-concurrent incomplete-collection changed-terminal-bytes wrong-collection-journal-pin wrong-normalized-run replayed-cue wrong-recipient-owner' -split ' '
        ReceiptSummary = 'Passed 2 rejoin receipt positives and 6 refusal fixtures.'
    }
}

function Confirm-FixtureRows([string] $Suite, [string[]] $Expected, [object[]] $Actual) {
    if ($Expected.Count -ne $Actual.Count) {
        throw "$Suite expected $($Expected.Count) rows, observed $($Actual.Count)."
    }
    for ($index = 0; $index -lt $Expected.Count; $index++) {
        $row = $Actual[$index]
        $wanted = $Expected[$index]
        $matchesExpected = $row -is [string] -and $row -ceq $wanted
        if ($wanted.Contains('<SHA256>')) {
            $pattern = '\A' + [regex]::Escape($wanted).Replace('<SHA256>', '[A-F0-9]{64}') + '\z'
            $matchesExpected = $row -is [string] -and $row -cmatch $pattern
        }
        if (!$matchesExpected) {
            throw "$Suite row $($index + 1) expected [$wanted], observed [$row]."
        }
    }
}

function Confirm-RejoinFixtureOutput([hashtable] $Fixture, [object[]] $Observed) {
    if ($Observed.Count -ne ($Fixture.ReceiptCases.Count + 2) -or
        @($Observed | Where-Object { $_ -isnot [string] }).Count -or
        $Observed[0] -cnotmatch $Fixture.Summary -or
        $Observed[-1] -cne $Fixture.ReceiptSummary) {
        throw 'Rejoin fixture did not publish both completion summaries.'
    }
    $lastCase = $Fixture.ReceiptCases.Count
    Confirm-FixtureRows 'rejoin receipt' @($Fixture.ReceiptCases | ForEach-Object { "PASS rejoin receipt $_" }) $Observed[1..$lastCase]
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
            } elseif ($fixture.ReceiptCases) {
                Confirm-RejoinFixtureOutput $fixture ($observed.ToArray())
                "PASS $suite suite: $($observed[0])"
                foreach ($case in $fixture.ReceiptCases) { "PASS $suite receipt/$case" }
                "PASS $suite receipt suite: $($observed[-1])"
            } elseif ($fixture.Positive) {
                if (!$observed.Count -or $observed[0] -isnot [pscustomobject] -or
                    $observed[0].Result -isnot [string] -or
                    $observed[0].Result -cne 'pass') {
                    throw "$suite did not publish a passing structured result in the first row."
                }
                Confirm-FixtureRows "$suite positive" $fixture.Positive $observed[0].Positive
                Confirm-FixtureRows "$suite negative" $fixture.Negative $observed[0].Negative
                $followup = $observed.GetRange(1, $observed.Count - 1).ToArray()
                Confirm-FixtureRows "$suite follow-up" $fixture.FollowupRows $followup
                foreach ($case in ($fixture.Positive + $fixture.Negative)) { "PASS $suite/$case" }
                foreach ($row in $followup) { "PASS $suite/$($row -creplace '\APASS:? ', '')" }
            } else {
                if (!$observed.Count -or $observed[0] -isnot [string] -or $observed[0] -cnotmatch $fixture.Summary) {
                    throw "$suite did not publish its expected completion summary in the first row."
                }
                $followup = $observed.GetRange(1, $observed.Count - 1).ToArray()
                Confirm-FixtureRows "$suite follow-up" $fixture.FollowupRows $followup
                "PASS $suite suite: $($observed[0])"
                foreach ($row in $followup) { "PASS $suite/$($row -creplace '\APASS:? ', '')" }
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
