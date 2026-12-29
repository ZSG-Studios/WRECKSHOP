param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-a-admitted-after-b';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows,$fixture)
        $first=$rows[0]; $rows[0]=$rows[1]; $rows[1]=$first
        $fixture.Launcher.phases[-1].peerRetirement.firstAdmissionSequence=1
    }}
'full-timeout-a-admitted-after-b'
