param($Snapshot)
if (!$Snapshot.ControlRequired) { throw 'No frame control request for this process' }
$frames = @(Get-FrameReadback $Snapshot 'movement')
foreach ($kind in $Snapshot.Kinds) {
    if ($kind.StartsWith('control-')) { $frames += Get-FrameReadback $Snapshot $kind }
}
$progress = $Snapshot.Progress
try {
    $control = Read-FrameControl $Snapshot.Rows $frames $Snapshot.Trace $Snapshot.Header $Snapshot.Directory $progress
    $control.criteria = 'needs-human-inspection'
    $control.images = @($frames | Where-Object { $_.kind.StartsWith('control-') })
} catch {
    $control = @{ status='unavailable'; requested=$true; scope='client-render-control'; reason=$_.Exception.Message }
    $control.criteria = if ($progress) { $progress.criteria } else { 'inconclusive' }
    if ($progress) {
        $control.attempts = $progress.attempts.ToArray()
        $control.hold = $progress.hold
        $control.search = $progress.search
    }
}
$control
