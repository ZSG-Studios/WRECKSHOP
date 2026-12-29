param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
# Keep the exact authored ownership tick and the original watchdog after the anchor.
if ((Get-LivePreStartWaitSeconds 100L 2800L) -ne 75 -or
    (Get-LivePreStartWaitSeconds 2799L 2800L) -ne 31 -or
    (Get-LivePreStartWaitSeconds 2800L 2800L) -ne 30 -or
    (Get-LivePreStartWaitSeconds $null 2800L) -ne 30) { throw 'Unexpected trial pre-start wait' }
$sessionSource = Get-Content -LiteralPath "$tools/live/session.ps1" -Raw
if ($sessionSource -cnotmatch '\$waitSeconds = Get-LivePreStartWaitSeconds \(Get-LiveHostTick \$Context\) \$trial\.AnchorTick\s+Wait-LiveSignal \$Context \$adapter\.BeforeB \$adapter\.Signals\[\$adapter\.BeforeB\] -Seconds \$waitSeconds\b' -or
    !$sessionSource.Contains('throw ''Supplemental gameplay collection is held pending an approved producer and observation route''')) {
    throw 'Trial ownership wait or explicit collection hold changed'
}
