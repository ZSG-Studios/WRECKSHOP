$fault = Invoke-Probe $probeFile @('4', 'descending', '--commit-as-completed')
$difference = $fault.Problem ?? (Get-FirstDifference $expectedReport @(Get-ProbeReport $fault.Lines))
New-WorldOutcome '0A-N1' $(if ($difference -cne "line 32: expected 'event moved 101', actual 'event moved 108'") {
    "found $difference"
})
