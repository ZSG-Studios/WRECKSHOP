param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-ExpiryRefusal @{id='full-timeout-canonical-alias-duplicates-predicate';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Plan.Signals['b-crash-away']=$fixture.Plan.Signals.away
        $fixture.Launcher.phases[-1].signal='b-crash-away'
        $fixture.Expected.Samples[3].Id='b-crash-away'
    }}
'full-timeout-canonical-alias-duplicates-predicate'
