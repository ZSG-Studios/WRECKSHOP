param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
MustRefuse 'explicit startup in non-Full mode' 'reviewed ordinary Full startup handoff' {
    Confirm-LiveFullDisplayStartup @{mode='GameplayZero';identity=9L;children=@()} $f.Owner ('A'*64)
}
