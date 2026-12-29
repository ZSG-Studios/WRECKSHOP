#Requires -Version 7.2
. "$PSScriptRoot/../../../live/session/observations.ps1"
. "$PSScriptRoot/snapshot.ps1"
. "$PSScriptRoot/readback.ps1"
. "$PSScriptRoot/control.ps1"

# The legacy command reviews one role, preserving partial evidence even on refusal.
function Read-RoleFrameReport([string] $ValidationDirectory, [string] $Role) {
    $snapshot = Read-FrameSnapshot $ValidationDirectory $Role
    $report = $snapshot.Report
    if ($report.Contains('reason')) { return $report }
    if ($Role -ceq 'Blank') {
        $report.frames = @(& "$PSScriptRoot/cases/blank-window.ps1" $snapshot)
    } else {
        $report.frames = @(
            & "$PSScriptRoot/cases/movement-window.ps1" $snapshot
            & "$PSScriptRoot/cases/contact-after-movement.ps1" $snapshot
        )
        if ($snapshot.ControlRequired) {
            $report.frameControl = & "$PSScriptRoot/cases/held-frame-pair.ps1" $snapshot
            foreach ($kind in $snapshot.Kinds) {
                if ($kind.StartsWith('control-')) { $report.frames += $snapshot.Images[$kind] }
            }
            if ($report.frameControl.status -ceq 'unavailable') {
                $report.reason = $report.frameControl.reason
                return $report
            }
        }
    }
    if (@($report.frames | Where-Object status -CEQ 'needs-human-inspection').Count) {
        $report.status = 'needs-human-inspection'
    }
    $report
}
