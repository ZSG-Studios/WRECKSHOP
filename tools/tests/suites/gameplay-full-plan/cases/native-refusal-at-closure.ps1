param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$case=@{Name='native refusal at closure'; Change={$script:closedToy.Event.status='refused'};Expected='not accepted'}
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
& $case.Change
MustRefuse $case.Name $case.Expected {Confirm-LiveFullDisplaySessionClosure $f.Context}
