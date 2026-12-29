param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$begin = @{ tick=3063; sequence=10; began=$true; snapshot=@{bodyId=9} }
$cue = @{ id=7; tick=3064; sequence=12 }
$ack = @{ kind='validatedWorkerReply'; sequence=11; tick=3064; requestId=8; incarnation=1
    direction=1; contactAck=$true; contact=@{bodyId=9; beginTick=3063; cueId=7} }
$commits = @{'3063'=$begin; '3064'=@{tick=3064; sequence=14; began=$false; snapshot=@{bodyId=9}}}
$rows = @($begin,$ack,$cue,$commits['3064'])
$origin = Get-LiveRejoinContactOrigin $rows $commits $cue 9 3001 80
if ($origin.ContactCommit -ne 10 -or $origin.Acknowledgement -ne 11) { throw 'Wrong original contact references' }
$missing = 'Missing or ambiguous rejoin original contact acknowledgement'
Assert-Refused $missing { Get-LiveRejoinContactOrigin @($begin,$cue) $commits $cue 9 3001 80 }
Assert-Refused $missing { Get-LiveRejoinContactOrigin ($rows + @($ack)) $commits $cue 9 3001 80 }
$ack.contact.beginTick = 3064
Assert-Refused 'Validated worker contact does not follow physical begin' {
    Get-LiveRejoinContactOrigin $rows $commits $cue 9 3001 80
}
$ack.contact.beginTick = 3063
$begin.began = $false
Assert-Refused 'Original rejoin cue lacks its earlier physical begin and validated acknowledgement' {
    Get-LiveRejoinContactOrigin $rows $commits $cue 9 3001 80
}
[pscustomobject]@{Id='physical-begin-before-cue'}
