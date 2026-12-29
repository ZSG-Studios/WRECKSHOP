$probe = Get-WorldProbe '0A-P1' 1 'ascending'
$wrong = @($expectedReport)
$wrong[11] = $wrong[11].Replace('world 2 3 0', 'world 2 4 0')
$difference = Get-FirstDifference $wrong @(Get-ProbeReport $probe.Lines)
New-WorldOutcome '0A-N2' $(if ($probe.Problem) { $probe.Problem }
    elseif ($difference -cne "line 12: expected '$($wrong[11])', actual '$($expectedReport[11])'") { "found $difference" })
