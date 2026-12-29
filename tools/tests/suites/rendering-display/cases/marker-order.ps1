param([hashtable]$Inputs = @{})
. "$PSScriptRoot/../common.ps1"
. "$tools/live/session/viewer-display.ps1"
$target = @{kind='laneCommit';tick=5241;sequence=7}
$row = @{kind='viewerDisplay';tick=5241;sequence=6}
Assert-LiveViewerDisplayPublishOrder $row $target
$row.sequence = 8
Assert-DisplayRefusal { Assert-LiveViewerDisplayPublishOrder $row $target } 'must precede its same-tick commit'
$row.sequence = 6
$row.tick = 5242
Assert-DisplayRefusal { Assert-LiveViewerDisplayPublishOrder $row $target } 'must precede its same-tick commit'
'PASS viewerDisplay precedes its same-tick commit'
