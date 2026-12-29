param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$case=@{Name='incomplete authority footer'; Change={$script:closedToy.Footer.stopComplete=$false};Expected='complete Full display authority footer'}
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
& $case.Change
MustRefuse $case.Name $case.Expected {Confirm-LiveFullDisplaySessionClosure $f.Context}
