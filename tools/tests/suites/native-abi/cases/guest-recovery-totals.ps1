param([hashtable] $State)

# Every refusal is followed by a good exchange. Only the totals report that recovery.
$reported = @($State.Lines -cmatch '^\d+ accepted,')
if ($reported.Count -ne 1 -or $reported[0] -cne $State.Totals) {
    "results: $($State.Guest) did not report $($State.Totals)"
}
