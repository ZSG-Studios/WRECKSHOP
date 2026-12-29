#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$fixtureCases = [ordered]@{
    'immediate-after-crash'=@{Proof='crash-rejoin-inside-timeout'}
    'concurrent-original-exits'=@{Proof='concurrent-same-player'; ExitAfterPresentation=$true}
    'concurrent-original-cleans'=@{Proof='concurrent-same-player'}
    'late-presentation'=@{Proof='concurrent-same-player'; LatePresentation=$true; Error='*lacked observed overlap*'}
    'expired-replacement'=@{Proof='crash-rejoin-inside-timeout'; ExpiryEquality=$true; Error='*before expiry*'}
    'missing-producer'=@{Proof='concurrent-same-player'; MissingProducer=$true; Error='*missed the host tick deadline*'}
    'wrong-presentation-process'=@{Proof='concurrent-same-player'; WrongProcess=$true; Error='*does not match the replacement process*'}
    'wrong-registry-pin'=@{Proof='concurrent-same-player'; WrongPin=$true; Error='*registry differs*'}
}
$observerIds = @('live-original-after-frame','crash-exit-before-replacement','observer-missing-overlap','observer-reversed-events','observer-equal-observation-times','observer-foreign-process','observer-foreign-frame','observer-already-exited','observer-unknown-lifetime','observer-missing-crash-exit','observer-reversed-crash-start')
$rows = @((& "$PSScriptRoot/../suites/gameplay-variants/run.ps1").Cases.Value)
$originals = @($rows | Select-Object -First $fixtureCases.Count)
Assert-GameplayOrder 'gameplay-variants' @($fixtureCases.Keys) @($originals.Case)
Assert-GameplayOrder 'gameplay-variants observer' $observerIds @($rows | Select-Object -Skip $fixtureCases.Count)
foreach ($row in $originals) {
    $spec = $fixtureCases[$row.Case]
    $outcome = if ($spec.Error) { 'expected refusal' } else { 'collection' }
    if ($row.Verdict -cne 'pass' -or $row.Proof -cne $spec.Proof -or $row.Observed -cne $outcome) {
        throw "Unexpected scenario result for $($row.Case)"
    }
    $row | Select-Object Case,Verdict,Observed
}
"Fixtures: $(@($originals.Directory | Select-Object -Unique) -join ', ')"
