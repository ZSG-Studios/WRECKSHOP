param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
$result=Confirm-LiveFullDisplaySessionClosure $f.Context
MustRefuse 'closed application cannot be read twice' 'closure was already checked' {Confirm-LiveFullDisplaySessionClosure $f.Context}
if($closedCalls -ne 1){throw 'Duplicate closed review touched the data owner'}
