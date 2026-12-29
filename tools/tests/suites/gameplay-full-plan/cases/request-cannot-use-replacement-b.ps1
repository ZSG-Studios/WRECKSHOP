param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
$f.Context.active.B.record.identity=103L
MustRefuse 'request cannot use replacement B' 'original B readiness' {Submit-ToyFull $f}
