param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

# Include all samples at the closing time and keep settlement work outside the grade.
$ticks = @(
    @{ sequence = 1; elapsedNs = 15000000000L; tick = 901; completed = 900; scheduled = 900; debt = 0 }
    @{ sequence = 2; elapsedNs = 75000000000L; tick = 902; completed = 901; scheduled = 901; debt = 0 }
    @{ sequence = 3; elapsedNs = 75000000000L; tick = 903; completed = 902; scheduled = 902; debt = 0 }
    @{ sequence = 4; elapsedNs = 75000000001L; tick = 904; completed = 903; scheduled = 903; debt = 0 }
)
$window = Get-PerformanceWindow $ticks 15000000000d 1d
if ($window.rows.Count -ne 2 -or $window.rows[-1].sequence -ne 3 -or $window.after.sequence -ne 3) {
    throw 'Closing clock tie omitted or settlement tail counted.'
}
$grade = @{}
Test-AuthorityPerformance $window $grade
if ($grade.verdict -cne 'Fail' -or $grade.reason -cne 'Authority tick identity differs from the committed count.') {
    throw 'Shifted authority tick labels were not refused.'
}

Set-PerformanceSample $Captures.server 3601 @{ scheduled = 4501; debt = 1 }
Assert-PerformanceReport $Manifest $Captures -Server Fail -ServerReason '60 Hz cadence or boundary debt gate failed.'
