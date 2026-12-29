$probe = Get-WorldProbe '0A-P3' 4 'ascending'
New-WorldOutcome '0A-P3' (Test-ProbeRun $probe $expectedReport 4 '101 102 103 104 105 106 107 108')
