param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-phase-disagrees';reason='phase disagrees with native retirement';change={
        param($row,$fresh,$rows,$fixture) $fixture.Launcher.phases[-1].peerRetirement.idleMilliseconds=10001
    }}
'full-timeout-phase-disagrees'
