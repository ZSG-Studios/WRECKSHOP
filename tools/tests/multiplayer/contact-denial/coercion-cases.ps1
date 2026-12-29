$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/cases.ps1"
$coercions = @(
    @{Name='authority-body';Reason='Physical mismatch at +59';Edit={param($w) $w.Authority[0].BodyId=$true}}
    @{Name='authority-owner';Reason='Physical mismatch at +59';Edit={param($w) $w.Authority[0].Owner=$true}}
    @{Name='authority-edge';Reason='Physical mismatch at +82';Edit={param($w) $w.Authority[23].Edge=$true}}
    @{Name='cue-role';Reason='Restored cue mismatch at Host';Edit={param($w) $w.Cues[0].Role=$true}}
    @{Name='cue-body';Reason='Restored cue mismatch at Host';Edit={param($w) $w.Cues[0].BodyId=$true}}
    @{Name='cue-begin';Reason='Restored cue mismatch at Host';Edit={param($w) $w.Cues[0].BeginRef=$true}}
    @{Name='denied-begin';Reason='External verdicts do not bind distinct begins';Edit={param($w) $w.Evidence.DeniedBeginRef=$true}}
    @{Name='restored-begin';Reason='External verdicts do not bind distinct begins';Edit={param($w) $w.Evidence.RestoredBeginRef=$true}}
)
foreach ($case in $coercions) {
    $w = New-Witness
    & $case.Edit $w
    $message = $null
    try { $null = Compare-QA46PhysicalTrial @w } catch { $message = $_.Exception.Message }
    if ($message -cne $case.Reason) { throw "Unexpected verdict for $($case.Name): $message" }
    "PASS coercion-$($case.Name)"
}
