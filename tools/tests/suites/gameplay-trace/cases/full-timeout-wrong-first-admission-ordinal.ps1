param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-wrong-first-admission-ordinal';reason='phase lacks the matched retirement';change={
        param($row,$fresh,$rows,$fixture) $fixture.Launcher.phases[-1].peerRetirement.firstAdmissionSequence=1
    }}
'full-timeout-wrong-first-admission-ordinal'
