param($Snapshot)
if ($Snapshot.Report.role -cne 'Blank') { throw 'Expected the Blank launcher witness' }
Get-FrameReadback $Snapshot 'blank'
