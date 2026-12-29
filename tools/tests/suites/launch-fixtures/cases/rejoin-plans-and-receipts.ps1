#Requires -Version 7.2
param([string] $Producer, [Collections.Generic.List[object]] $Observed)
$suite = 'rejoin'
$fixture = @{
    Summary = '^Passed two rejoin plans and 22 disproof fixtures\. Inputs: .+$'
    ReceiptCases = 'complete-crash complete-concurrent incomplete-collection changed-terminal-bytes wrong-collection-journal-pin wrong-normalized-run replayed-cue wrong-recipient-owner' -split ' '
    ReceiptSummary = 'Passed 2 rejoin receipt positives and 6 refusal fixtures.'
}
Invoke-FixtureProducer $Producer $observed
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

Confirm-RejoinFixtureOutput $fixture ($observed.ToArray())
"PASS $suite suite: $($observed[0])"
foreach ($case in $fixture.ReceiptCases) { "PASS $suite receipt/$case" }
"PASS $suite receipt suite: $($observed[-1])"
