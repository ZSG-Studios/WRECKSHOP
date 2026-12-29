#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$negatives = @(
    @{id='client-process-mismatch'}
    @{id='host-session-mismatch'}
    @{id='unrelated-readback-frame'}
    @{id='replacement-epoch-mismatch'}
    @{id='deadline-equality'}
    @{id='before-retirement'}
    @{id='wrong-player'}
    @{id='timeout-is-not-replacement'}
    @{id='dropped-authority-row'}
    @{id='unqualified-authority-footer'}
)
$result = [pscustomobject]@{
    Result='pass'
    Positive=@('concurrent-matched-observations','readback-before-complete-authority-row','immediate-replacement-after-append')
    Missing=@('extraction-only','missing-observed-expiry')
    Negative=@($negatives.id)
}
$additional = @('native-proof-after-footer','missing-retirement-point','missing-admission-point','legacy-expiry-substitution','wrong-retirement-reference','foreign-clock-epoch','disabled-timer','retirement-at-deadline','timing-accepted','timing-missing-frame','timing-malformed-sequence','timing-missing-header','timing-header-only')
$observed = @((& "$PSScriptRoot/../suites/gameplay-replacement/run.ps1").Cases.Value)
Assert-GameplayOrder 'gameplay-replacement' ($result.Positive + $result.Missing + $result.Negative + $additional) $observed
$result
