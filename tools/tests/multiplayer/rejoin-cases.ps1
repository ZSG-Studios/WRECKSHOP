#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$legacy = @(
    @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change='admission-at-deadline'}
    @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change='timeout-instead-of-replacement'}
    @{Proof='crash-rejoin-inside-timeout'; Expected='Replacement did not follow the observed crash exit'; Change='clean-exit-in-crash-proof'}
    @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change='overlap-after-exit'}
    @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change='attempt-after-exit'}
    @{Proof='concurrent-same-player'; Expected='Missing distinct observed process order'; Change='reused-original-process'}
    @{Proof='concurrent-same-player'; Expected='Original holding state or replacement generation differs'; Change='changed-replacement-player'}
    @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change='foreign-retirement-host'}
    @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change='late-retirement-sequence'}
    @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change='historical-baseline-cue'}
    @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change='stale-baseline-owner'}
    @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change='gap-in-motion-window'}
    @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change='duplicate-generation-effect'}
    @{Proof='concurrent-same-player'; Expected='Wrong generation or movement request settled'; Change='stale-motion-generation'}
)
$native = @(
    @{Expected='Unsupported exact snapshot schema or domain'; Change='wrong-snapshot-schema'}
    @{Expected='Native expiry evidence differs from the observed rejoin binding'; Change='foreign-native-process'}
    @{Expected='Native expiry evidence differs from the observed rejoin binding'; Change='substituted-retirement-ref'}
    @{Expected='Missing replacement retirement before timeout'; Change='absent-native-point'}
    @{Expected='Claim substitutes exact bits under a journal reference'; Change='substituted-deadline-bits'}
    @{Expected='Native clock is absent or differs across observations'; Change='foreign-clock-epoch'}
    @{Expected='Native expiry events differ from the observed rejoin timing'; Change='changed-native-admission-tick'}
    @{Expected='Missing replacement retirement before timeout'; Change='both-events-at-deadline'}
)
$receiptCases=@(
    @{Id='complete-crash'}
    @{Id='complete-concurrent'}
    @{Id='incomplete-collection'}
    @{Id='changed-terminal-bytes'}
    @{Id='wrong-collection-journal-pin'}
    @{Id='wrong-normalized-run'}
    @{Id='replayed-cue'}
    @{Id='wrong-recipient-owner'}
)
$plans = @()
foreach ($proof in 'crash-rejoin-inside-timeout','concurrent-same-player') { $plans += $proof }
$observations = 'latest-confirmation-at-dispatch','physical-begin-before-cue',
    'first-eligible-confirmation','last-confirmation-before-target','before-first-eligible-confirmation','confirmed-at-target','confirmed-after-target','missing-replacement-motion'
$rows = @((& "$PSScriptRoot/../suites/gameplay-rejoin/run.ps1").Cases.Value)
$disproofs = $legacy + $native
$expected = $disproofs.Change + $plans + $observations + @($receiptCases | ForEach-Object { "receipt-$($_.Id)" })
Assert-GameplayOrder 'gameplay-rejoin' $expected @($rows.Id)
for ($i=0; $i -lt $disproofs.Count; $i++) {
    if ($rows[$i].Expected -cne $disproofs[$i].Expected -or $rows[$i].Proof -cne $disproofs[$i].Proof) {
        throw "Rejoin refusal differs for $($disproofs[$i].Change)"
    }
}
$directories = @($rows | Where-Object Id -CIn $plans | ForEach-Object Directory)
"Passed two rejoin plans and $($disproofs.Count) disproof fixtures. Inputs: $($directories -join ', ')"
foreach ($row in $rows | Where-Object { $_.Id.StartsWith('receipt-') }) {
    "PASS rejoin receipt $($row.Id.Substring(8))"
}
"Passed 2 rejoin receipt positives and 6 refusal fixtures."
