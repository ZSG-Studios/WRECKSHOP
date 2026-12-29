param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$case=@{Name='late result for another Host'; Change={$script:closedToy.AuthorityHeader.process=101};Expected='original Host capture'}
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
& $case.Change
MustRefuse $case.Name $case.Expected {Confirm-LiveFullDisplaySessionClosure $f.Context}
