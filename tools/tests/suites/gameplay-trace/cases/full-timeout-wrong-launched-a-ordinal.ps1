param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-wrong-launched-a-ordinal';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows,$fixture) $fixture.Launcher.processes[1].admissionSequence=2
    }}
'full-timeout-wrong-launched-a-ordinal'
