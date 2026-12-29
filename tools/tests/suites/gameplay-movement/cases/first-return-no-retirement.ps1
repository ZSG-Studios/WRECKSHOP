param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
Assert-MovementRefusal @{id='first-return-no-retirement';reason='First return lacks the local leave';read={
        Confirm-LiveFirstReturn $first $entry $next $actor @() @($take,$move) 1854 2054
    }}
'first-return-no-retirement'
