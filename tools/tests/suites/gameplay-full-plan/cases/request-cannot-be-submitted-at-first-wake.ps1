param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
$toyTicks.Clear();$toyTicks.Enqueue(4240L)
MustRefuse 'request cannot be submitted at first wake' 'original wake window' {Submit-ToyFull $f}
if($submitCalls -or $closedCalls){throw 'Expired submission touched its data owner'}
