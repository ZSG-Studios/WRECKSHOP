param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$case=@{Name='early native application'; Change={$script:closedToy.Event.tick=3750;$script:closedToy.Journal.Rows[5].tick=3750};Expected='after original B baseline|predates'}
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
& $case.Change
MustRefuse $case.Name $case.Expected {Confirm-LiveFullDisplaySessionClosure $f.Context}
