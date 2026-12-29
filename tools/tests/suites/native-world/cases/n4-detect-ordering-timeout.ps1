# Reject an early stall even if it also times out.
$hung = Invoke-Probe $probeFile @('4', 'ascending', '--hang') 5
New-WorldOutcome '0A-N4' $(if ($hung.Problem -cne 'timeout' -or $hung.Lines[-1] -cne 'ordering') {
    "found $($hung.Problem)"
})
