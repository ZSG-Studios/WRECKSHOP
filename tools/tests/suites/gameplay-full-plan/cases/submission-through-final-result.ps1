param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
Submit-ToyFull $f
$f.Context.active.Clear()
$result=Confirm-LiveFullDisplaySessionClosure $f.Context
if($closedCalls -ne 1 -or ![object]::ReferenceEquals($result.Event,$closedToy.Event) -or $result.Event.tick -ne 3751){
    throw 'Closure failed to retain the original native result'
}
'PASS Full submission before wake and authentic result after closure'
