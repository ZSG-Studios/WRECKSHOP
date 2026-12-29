param($Snapshot)
if ($Snapshot.Report.role -ceq 'Blank') { throw 'Expected the selected client launcher receipt' }
Get-FrameReadback $Snapshot 'movement'
