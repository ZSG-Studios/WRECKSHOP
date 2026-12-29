$probe = Get-WorldProbe '0A-P1' 1 'ascending'
New-WorldOutcome '0A-P1' (Test-ProbeRun $probe $expectedReport 1 '101 102 103 104 105 106 107 108')
