param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
$effects = @($take,$move)
$move.bodyId = 10
Assert-MovementRefusal @{id='first-return-different-body'; reason='First return lacks released control'; read={
    Confirm-LiveFirstReturn $first $entry $next $actor @($retired) $effects 1854 2054
}}
'first-return-different-body'
