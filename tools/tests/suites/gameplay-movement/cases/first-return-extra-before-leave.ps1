param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
$extra = $move.Clone()
$extra.tick = 1858
$extra.targetTick = 1858
$extra.sequence = 14
$extra.requestId = 82
$extra.inputSequence = 30
Assert-MovementRefusal @{id='first-return-extra-before-leave'; reason='First return lacks the local leave'; read={
    Confirm-LiveFirstReturn $first $entry $next $actor @($retired) @($extra,$take,$move) 1854 2054
}}
'first-return-extra-before-leave'
