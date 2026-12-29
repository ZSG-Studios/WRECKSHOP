param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../session.ps1"
$f=New-ToyFullSession
$f.Owner.Selection.ScenarioSha256='E'*64
MustRefuse 'startup selection differs from reviewed scenario' 'reviewed ordinary Full startup handoff' {
    Confirm-LiveFullDisplayStartup @{mode='Full';identity=9L;children=@()} $f.Owner ('A'*64)
}
