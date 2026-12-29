# An update can start at zero debt and finish without a fixed visit.
$row = $updates[0].Clone()
$row.committedBefore = $row.committedAfter
$row.timelineBefore = $row.timelineAfter
$row.fixedStarted = $row.fixedFinished = 0
$row.fixedPhases = @()
$row.driver = $row.driver.Clone()
$row.driver.admittedVisits = 0
$row.probeBefore2d = $row.probeAfter2d.Clone()
$row.probeBefore3d = $row.probeAfter3d.Clone()
$prior = @{}
Assert-H11FixedVisits $row @{} $solveContexts $prior
$row.probeAfter2d = $row.probeAfter2d.Clone()
$row.probeAfter2d.xMetres += 0.01
Refuse 'displacement without a fixed visit' '2d moved outside the final solve bracket' {
    Assert-H11FixedVisits $row @{} $solveContexts $prior
}
