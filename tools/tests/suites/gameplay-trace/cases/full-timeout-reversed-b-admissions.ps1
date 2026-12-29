param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-reversed-b-admissions';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows,$fixture)
        $first=$rows[1]; $rows[1]=$rows[2]; $rows[2]=$first
        $fixture.Launcher.phases[-1].peerRetirement.admissionSequence=2
        $fixture.Launcher.phases[-1].peerRetirement.firstAdmissionSequence=3
    }}
'full-timeout-reversed-b-admissions'
