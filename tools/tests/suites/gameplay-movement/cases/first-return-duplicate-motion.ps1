param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
$effects = @($take,$move)
$effects += $move.Clone()
Assert-MovementRefusal @{id='first-return-duplicate-motion'; reason='First return lacks the local leave'; read={
    Confirm-LiveFirstReturn $first $entry $next $actor @($retired) $effects 1854 2054
}}
'first-return-duplicate-motion'
