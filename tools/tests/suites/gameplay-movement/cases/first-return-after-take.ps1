param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
Assert-MovementRefusal @{id='first-return-after-take';reason='First return lacks ordered B retirement';read={
        $late=$retired.Clone(); $late.sequence=18; $late.tick=2021
        Confirm-LiveFirstReturn $first $entry $next $actor @($late) @($take,$move) 1854 2054
    }}
'first-return-after-take'
