# The public fixture names and the selectable case IDs are separate contracts.
# Keep supplemental IDs independent of both the compatibility scripts and the manifests.
function Get-Stage1ManifestInventory([hashtable] $Inventory) {
    $frozen = @{}
    foreach ($suite in $Inventory.Suites) { $frozen[$suite.Id] = $suite }
    $compareNames = @{
        positive = 'accept-25-authority-and-44-recipient-samples'
        missing = 'missing-b-entry-recipient'
        duplicate = 'duplicate-a-baseline-recipient'
        'wrong-tick' = 'wrong-recipient-tick'
        'cross-session' = 'cross-session-recipient'
        'bad-number' = 'string-body-revision'
        loss = 'dropped-trace-records'
    }
    $compare = @(foreach ($id in $frozen['live-observation-fixture'].Cases) {
        if ($compareNames.ContainsKey($id)) { $compareNames[$id] } else { $id }
        if ($id -ceq 'partial-effect') { 'wrong-recovery-step', 'stale-movement-revision' }
    })

    $replacement = $frozen['live-replacement-fixture']
    $additional = @(
        'native-proof-after-footer', 'missing-retirement-point', 'missing-admission-point'
        'legacy-expiry-substitution', 'wrong-retirement-reference', 'foreign-clock-epoch'
        'disabled-timer', 'retirement-at-deadline', 'timing-accepted', 'timing-missing-frame'
        'timing-malformed-sequence', 'timing-missing-header', 'timing-header-only'
    )
    $variants = $frozen['live-variants-fixture']
    $observers = @(
        'live-original-after-frame', 'crash-exit-before-replacement', 'observer-missing-overlap'
        'observer-reversed-events', 'observer-equal-observation-times', 'observer-foreign-process'
        'observer-foreign-frame', 'observer-already-exited', 'observer-unknown-lifetime'
        'observer-missing-crash-exit', 'observer-reversed-crash-start'
    )
    $rejoin = $frozen['live-rejoin-fixture']
    # The existing disproof inventory freezes diagnostics, several of which repeat.
    # A distinct selector must survive even when another case expects the same message.
    $disproofs = @(
        'admission-at-deadline', 'timeout-instead-of-replacement', 'clean-exit-in-crash-proof'
        'overlap-after-exit', 'attempt-after-exit', 'reused-original-process', 'changed-replacement-player'
        'foreign-retirement-host', 'late-retirement-sequence', 'historical-baseline-cue'
        'stale-baseline-owner', 'gap-in-motion-window', 'duplicate-generation-effect', 'stale-motion-generation'
        'wrong-snapshot-schema', 'foreign-native-process', 'substituted-retirement-ref', 'absent-native-point'
        'substituted-deadline-bits', 'foreign-clock-epoch', 'changed-native-admission-tick', 'both-events-at-deadline'
    )
    $observations = @(
        'latest-confirmation-at-dispatch', 'physical-begin-before-cue', 'first-eligible-confirmation'
        'last-confirmation-before-target', 'before-first-eligible-confirmation', 'confirmed-at-target'
        'confirmed-after-target', 'missing-replacement-motion'
    )
    $receipts = @($rejoin.ReceiptCases | ForEach-Object { "receipt-$_" })
    $producers = @(
        'graph-row-order', 'compare-row-order', 'observations-and-projection-rows', 'trace-verdicts'
        'performance-and-h11-rows', 'impairment-row-order', 'pins-run-summary', 'rejoin-plans-and-receipts'
    )
    $families = @($producers | ForEach-Object { $_.Split('-')[0] })
    if (($families -join '/') -cne ($frozen['live-offline-fixtures'].Cases -join '/')) {
        throw 'Offline fixture families differ from the eight registered producers.'
    }
    [ordered]@{
        'gameplay-compare' = $compare
        'gameplay-observations' = $frozen['live-normalizer-positive'].Cases + $frozen['live-normalizer-negative'].Cases
        'gameplay-impairment' = $frozen['live-impairment-fixture'].Cases
        'gameplay-trace' = $frozen['live-trace-positive'].Cases + $frozen['live-trace-negative'].Cases
        'gameplay-replacement' = $replacement.Pass + @('extraction-only', 'missing-observed-expiry') + $replacement.Refused + $additional
        'gameplay-variants' = $variants.Pass + $variants.Refused + $observers
        'gameplay-rejoin' = $disproofs + $rejoin.Cases + $observations + $receipts
        'launch-fixtures' = $producers
    }
}

function Compare-Stage1Manifest([string] $Directory, [string[]] $Expected) {
    $suite = Read-RegisteredSuite $Directory
    $problems = @(Compare-Cases $Expected $suite.Cases.Id)
    if ($problems) { return $problems }
    if (($Expected -join '/') -cne ($suite.Cases.Id -join '/')) { 'results: fixture case order differs' }
    foreach ($entry in $suite.Cases) {
        if ($entry.File -cne [IO.Path]::Combine($suite.Root, 'cases', "$($entry.Id).ps1")) {
            "results: wrong file for $($entry.Id)"
        }
    }
}
