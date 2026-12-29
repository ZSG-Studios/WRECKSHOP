param($Manifest, $Roles)

# The supported 60 Hz grade and the stricter headroom target are separate.
$authority = $Roles.authority
Complete-AuthorityPerformance $authority
if ($authority.headroomTarget -cnotin 'Pass','Fail') { throw 'Missing authority headroom assessment.' }
Write-Host "PF1 authority $($authority.process) $($authority.verdict), critical-work p99 $($authority.criticalWork.statisticsNs.p99) ns, headroom target $($authority.headroomTarget)."
$authority
