param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
$toyTicks.Clear();$toyTicks.Enqueue(4239L);$toyTicks.Enqueue(4240L)
$null = MustRefuse 'submission return at wake refuses' 'original wake window' {Submit-ToyFull $f}
MustRefuse 'submitted request cannot be retried' 'original B readiness' {Submit-ToyFull $f}
