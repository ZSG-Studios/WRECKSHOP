param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$case=@{Name='native application at wake'; Change={$script:closedToy.Event.tick=4240;$script:closedToy.Journal.Rows[5].tick=4240};Expected='wake window'}
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
& $case.Change
MustRefuse $case.Name $case.Expected {Confirm-LiveFullDisplaySessionClosure $f.Context}
