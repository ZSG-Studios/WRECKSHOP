#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$result = [pscustomobject]@{
    Result='pass'
    Positive=@('disconnect-and-sparse-worker-restart','independent-disagreement-preserved','baseline-replay-remains-visible','bounded-interruption-prefix-and-fresh-commit','launcher-and-sidecar-without-legacy-receipt','native-validator-copies-and-unchanged-state','full-native-timeout-retirement')
    Negative=@()
}
$refusals = @(
    @{id='incomplete-collection'}
    @{id='wrong-client-attempt'}
    @{id='missing-worker-footer'}
    @{id='wrong-worker-pid'}
    @{id='wrong-worker-tick'}
    @{id='missing-launcher-interruption-receipt'}
    @{id='wrong-interrupted-child-exit'}
    @{id='uncommitted-prefix'}
    @{id='unproven-prefix-gap'}
    @{id='missing-fresh-commit'}
    @{id='missing-complete-host-stop'}
    @{id='missing-view-observation'}
    @{id='missing-peer-expiry'}
    @{id='missing-qualification-row'}
    @{id='refused-already-exited'}
    @{id='qualification-wrong-requested-incarnation'}
    @{id='qualification-unrelated-tick'}
    @{id='qualification-wrong-exit'}
    @{id='unrelated-qualification-in-normal-run'}
    @{id='launcher-recovery-cites-unrelated-row'}
    @{id='native-validator-arming-only'}
    @{id='native-control-receipt-scope'}
    @{id='native-control-receipt-host'}
    @{id='native-validator-unproven-result'}
    @{id='native-validator-unrelated-request'}
    @{id='native-validator-duplicate'}
    @{id='native-validator-authority-change'}
    @{id='native-validator-recipient-change'}
    @{id='full-timeout-canonical-kind-mislabeled'}
    @{id='full-timeout-canonical-omitted'}
    @{id='full-timeout-canonical-sample-duplicated'}
    @{id='full-timeout-canonical-alias-duplicates-predicate'}
    @{id='full-timeout-missing-native-retirement'}
    @{id='full-timeout-missing-receipt'}
    @{id='full-timeout-at-exclusive-cutoff'}
    @{id='full-timeout-unknown-kind'}
    @{id='full-timeout-unknown-cause'}
    @{id='full-timeout-missing-idle'}
    @{id='full-timeout-short-idle'}
    @{id='full-timeout-duplicate-retirement'}
    @{id='full-timeout-retired-before-admission'}
    @{id='full-timeout-replacement-before-retirement'}
    @{id='full-timeout-receipt-disagrees'}
    @{id='full-timeout-reversed-b-admissions'}
    @{id='full-timeout-a-admitted-after-b'}
    @{id='full-timeout-late-prior-retirement'}
    @{id='full-timeout-wrong-first-admission-ordinal'}
    @{id='full-timeout-wrong-launched-a-ordinal'}
    @{id='full-timeout-phase-disagrees'}
)
$result.Negative = @($refusals.id)
$observed = @((& "$PSScriptRoot/../suites/gameplay-trace/run.ps1").Cases.Value)
Assert-GameplayOrder 'gameplay-trace' ($result.Positive + $result.Negative) $observed
$movement = @((& "$PSScriptRoot/../suites/gameplay-movement/run.ps1").Cases.Value)
Assert-GameplayOrder 'gameplay-movement' @('five-movement-checkpoints','protocol-movement-checkpoints','six-lane-boundaries','first-return-retirement','early-entry-disagreement','early-dwell-disagreement','lane-wrong-outward','lane-wrong-snapshot','first-return-no-retirement','first-return-after-take',
    'first-return-stale-owner','first-return-different-body','first-return-duplicate-motion','first-return-lagging-client','first-return-extra-before-leave') $movement
$result
